import 'dart:async';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/driver_availability.dart';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/background_location_service.dart';
import 'package:driver_app/core/services/driver_location_tracker.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/network_monitor.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:flutter/foundation.dart';

/// Result returned by an authenticated GO212 backend confirmation probe.
enum BackendProbeResult {
  confirmed,
  unreachable,
  unauthorized,
}

/// Centralized, UI-agnostic single source of truth for automatic driver presence.
///
/// Enforces:
/// - OS network loss immediately invalidates online state (never waits 28s).
/// - No optimistic ONLINE transitions — authenticated backend probe required.
/// - Single-flight verification with session-generation and connectivity-generation
///   guards so late/stale responses or repeated taps can NEVER bypass offline checks.
/// - Working-shift intent (`onShift` / `offShift`) strictly separated from connectivity.
/// - Always allows ending shift / logging out locally even with zero internet.
/// - Service-agnostic across all current and future GO212 services.
class DriverAvailabilityController extends ChangeNotifier {
  DriverAvailabilityController({
    TokenStorage? tokenStorage,
    DriverStore? driverStore,
    MissionOfferCoordinator? offerCoordinator,
    NetworkMonitor? networkMonitor,
    Future<BackendProbeResult> Function({required bool onShift})? probeBackend,
    Future<void> Function(String driverId)? connectSocket,
    Future<void> Function({required String reason})? notifyOffline,
    void Function()? disconnectSocket,
    Future<void> Function()? startForegroundGps,
    Future<void> Function()? stopForegroundGps,
    Future<bool> Function({bool appInForeground})? startBackgroundService,
    Future<void> Function()? stopBackgroundService,
    DateTime Function()? now,
  })  : _storage = tokenStorage ?? AppStorage.tokens,
        _store = driverStore ?? DriverStore.instance,
        _offers = offerCoordinator ?? MissionOfferCoordinator.instance,
        _network = networkMonitor ?? NetworkMonitor.instance,
        _probeOverride = probeBackend,
        _connectSocket =
            connectSocket ?? DriverSocketService.instance.connectDashboard,
        _notifyOffline =
            notifyOffline ?? DriverSocketService.instance.notifyExplicitOffline,
        _disconnectSocket =
            disconnectSocket ?? DriverSocketService.instance.disconnect,
        _startForegroundGps = startForegroundGps ??
            DriverLocationTracker.instance.startForegroundTracking,
        _stopForegroundGps =
            stopForegroundGps ?? DriverLocationTracker.instance.stopTracking,
        _startBackgroundService = startBackgroundService ??
            BackgroundLocationService.instance.startIfAuthorizedAndPermitted,
        _stopBackgroundService =
            stopBackgroundService ?? BackgroundLocationService.instance.stop,
        _now = now ?? DateTime.now;

  static final DriverAvailabilityController instance =
      DriverAvailabilityController();

  final TokenStorage _storage;
  final DriverStore _store;
  final MissionOfferCoordinator _offers;
  final NetworkMonitor _network;
  final Future<BackendProbeResult> Function({required bool onShift})?
      _probeOverride;
  final Future<void> Function(String driverId) _connectSocket;
  final Future<void> Function({required String reason}) _notifyOffline;
  final void Function() _disconnectSocket;
  final Future<void> Function() _startForegroundGps;
  final Future<void> Function() _stopForegroundGps;
  final Future<bool> Function({bool appInForeground}) _startBackgroundService;
  final Future<void> Function() _stopBackgroundService;
  final DateTime Function() _now;

  DriverAvailabilityState _state = DriverAvailabilityState.initial();
  NetworkSnapshot _currentNetwork = NetworkSnapshot.offline;
  StreamSubscription<NetworkSnapshot>? _networkSub;
  VoidCallback? _storeListener;
  bool _initialized = false;

  int _sessionGeneration = 0;
  int _connectivityGeneration = 0;
  Future<bool>? _inFlightVerification;

  DriverAvailabilityState get state => _state;
  NetworkSnapshot get currentNetwork => _currentNetwork;
  int get sessionGeneration => _sessionGeneration;
  int get connectivityGeneration => _connectivityGeneration;

  void _log(String event, {String? detail}) {
    if (kDebugMode) {
      final suffix = (detail != null && detail.isNotEmpty) ? ' | $detail' : '';
      debugPrint(
        '[AVAILABILITY] $event -> display=${_state.displayStatus.name} '
        'shift=${_state.shiftState.name} net=${_state.networkState.name} '
        'backend=${_state.backendState.name} socket=${_state.socketState.name} '
        'online=${_state.isEffectivelyOnline} sg=$_sessionGeneration '
        'cg=$_connectivityGeneration$suffix',
      );
    }
  }

  void _emitState(DriverAvailabilityState next, {String? logEvent, String? detail}) {
    final prevOnline = _state.isEffectivelyOnline;
    _state = next;
    if (_store.isOnline != next.isEffectivelyOnline) {
      _store.applyConfirmedOnline(next.isEffectivelyOnline);
    }
    if (logEvent != null || prevOnline != next.isEffectivelyOnline) {
      _log(logEvent ?? 'online_changed', detail: detail);
    }
    notifyListeners();
  }

  /// Starts real-time OS network monitoring and mission-state mirroring once.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _storeListener = _syncMissionFlagFromStore;
    _store.addListener(_storeListener!);
    _syncMissionFlagFromStore();

    _currentNetwork = await _network.getCurrentStatus();
    _emitState(
      _state.copyWith(
        networkState: _mapNetworkState(_currentNetwork),
        backendState: _currentNetwork.isUsable
            ? _state.backendState
            : BackendReachabilityState.unreachable,
        serverConfirmedOnline:
            _currentNetwork.isUsable ? _state.serverConfirmedOnline : false,
      ),
      logEvent: 'init_network',
      detail: 'transport=${_currentNetwork.transport}',
    );

    _networkSub?.cancel();
    _networkSub = _network.watch().listen(_onNetworkSnapshot);
  }

  @override
  void dispose() {
    _networkSub?.cancel();
    _networkSub = null;
    if (_storeListener != null) {
      _store.removeListener(_storeListener!);
      _storeListener = null;
    }
    _initialized = false;
    super.dispose();
  }

  void _syncMissionFlagFromStore() {
    final hasActive =
        _store.missions.any((m) => m.status == MissionStatus.active);
    if (hasActive != _state.hasActiveMission) {
      _state = _state.copyWith(hasActiveMission: hasActive);
      notifyListeners();
    }
  }

  DriverNetworkState _mapNetworkState(NetworkSnapshot snap) {
    if (!snap.hasInterface) return DriverNetworkState.offline;
    if (!snap.hasValidatedInternet) return DriverNetworkState.interfaceOnly;
    return DriverNetworkState.usable;
  }

  void _onNetworkSnapshot(NetworkSnapshot snapshot) {
    final changed = snapshot != _currentNetwork;
    _currentNetwork = snapshot;
    if (!changed) return;

    _connectivityGeneration += 1;

    if (!snapshot.isUsable) {
      // OS reports no usable internet -> IMMEDIATE offline invalidation (never wait 28s).
      unawaited(_invalidateOnlineImmediately(
        networkState: _mapNetworkState(snapshot),
        reason: snapshot.hasInterface
            ? 'network_interface_without_internet'
            : 'network_lost',
      ));
      return;
    }

    // Usable internet restored: update OS network state immediately, NEVER set online optimistically!
    if (_state.authenticated && _state.shiftState == DriverShiftState.onShift) {
      _emitState(
        _state.copyWith(
          networkState: DriverNetworkState.usable,
          backendState: BackendReachabilityState.verifying,
          serverConfirmedOnline: false,
          verifying: true,
        ),
        logEvent: 'network_restored_on_shift',
        detail: 'transport=${snapshot.transport}',
      );
      unawaited(revalidate(reason: 'network_restored'));
    } else {
      // Outside working shift (or unauthenticated): clear offline state WITHOUT going online or starting GPS!
      _emitState(
        _state.copyWith(
          networkState: DriverNetworkState.usable,
          backendState: BackendReachabilityState.unknown,
          serverConfirmedOnline: false,
          verifying: false,
        ),
        logEvent: 'network_restored_off_shift',
        detail: 'transport=${snapshot.transport}',
      );
    }
  }

  Future<void> _invalidateOnlineImmediately({
    required DriverNetworkState networkState,
    required String reason,
  }) async {
    _inFlightVerification = null;
    _offers.dismissActiveOffer();
    _emitState(
      _state.copyWith(
        networkState: networkState,
        backendState: BackendReachabilityState.unreachable,
        socketState: DriverSocketState.disconnected,
        serverConfirmedOnline: false,
        verifying: false,
        statusMessage: 'Vérifiez votre connexion Internet.',
      ),
      logEvent: reason,
    );

    // Halt live foreground GPS emissions and socket transport cleanly.
    // Active mission data inside DriverStore stays intact for read-only display.
    _disconnectSocket();
    try {
      await _stopForegroundGps();
    } catch (_) {}
  }

  Future<BackendProbeResult> _defaultProbeBackend({required bool onShift}) async {
    try {
      final token = await _storage.getAccessToken();
      if (token == null || token.isEmpty) {
        return BackendProbeResult.unauthorized;
      }

      final meRes = await DriverApiClient.instance.get(
        '/api/v1/auth/driver/me',
        timeout: const Duration(seconds: 5),
      );
      if (meRes.statusCode == 401 || meRes.statusCode == 403) {
        return BackendProbeResult.unauthorized;
      }
      if (meRes.statusCode != 200) {
        return BackendProbeResult.unreachable;
      }

      // When on shift, best-effort D1.6 presence confirmation (404 tolerated on pre-D1.6 backend).
      if (onShift) {
        try {
          final beatRes = await DriverApiClient.instance.post(
            '/api/v1/drivers/presence/heartbeat',
            body: {
              'dutyStatus': 'on_duty',
              'gpsStatus': _state.gpsAvailability.wireValue,
              'source': 'app_verify',
            },
            timeout: const Duration(seconds: 4),
          );
          if (beatRes.statusCode == 401 || beatRes.statusCode == 403) {
            return BackendProbeResult.unauthorized;
          }
          if (beatRes.statusCode >= 500) {
            return BackendProbeResult.unreachable;
          }
        } catch (_) {
          // If heartbeat endpoint fails transiently with network error after /me passed,
          // treat as unreachable so we never fabricate confirmed availability.
          return BackendProbeResult.unreachable;
        }
      }

      return BackendProbeResult.confirmed;
    } catch (_) {
      return BackendProbeResult.unreachable;
    }
  }

  /// Restores authenticated identity & persisted shift intent WITHOUT ever
  /// declaring the driver online from local storage.
  Future<void> restoreAuthenticatedSession({
    required String driverId,
    required bool persistedOnShift,
  }) async {
    _sessionGeneration += 1;
    _connectivityGeneration += 1;
    _inFlightVerification = null;

    _currentNetwork = await _network.getCurrentStatus();
    final netState = _mapNetworkState(_currentNetwork);

    _emitState(
      DriverAvailabilityState(
        authenticated: driverId.isNotEmpty,
        driverId: driverId.isNotEmpty ? driverId : null,
        shiftState: persistedOnShift
            ? DriverShiftState.onShift
            : DriverShiftState.offShift,
        networkState: netState,
        backendState: _currentNetwork.isUsable
            ? BackendReachabilityState.verifying
            : BackendReachabilityState.unreachable,
        socketState: DriverSocketState.disconnected,
        serverConfirmedOnline: false, // NEVER restore ONLINE from cache/storage!
        gpsAvailability: _state.gpsAvailability,
        hasActiveMission:
            _store.missions.any((m) => m.status == MissionStatus.active),
        verifying: _currentNetwork.isUsable && persistedOnShift,
      ),
      logEvent: 'session_restored',
      detail: 'persistedOnShift=$persistedOnShift',
    );

    if (!persistedOnShift) {
      await _stopForegroundGps();
      await _stopBackgroundService();
      _disconnectSocket();
      return;
    }

    await revalidate(reason: 'cold_start');
  }

  /// Explicit working-shift activation (`Démarrer mon service`).
  ///
  /// Single-flight, requires usable OS internet AND authenticated server confirmation.
  /// Never writes `keyDutyOnline = 'true'` or sets ONLINE optimistically.
  Future<bool> startShift(String driverId) async {
    if (driverId.isEmpty || !_state.authenticated) {
      _log('start_shift_rejected', detail: 'unauthenticated');
      return false;
    }

    if (_inFlightVerification != null) {
      _log('start_shift_coalesced_single_flight');
      return _inFlightVerification!;
    }

    final future = _executeStartShift(driverId);
    _inFlightVerification = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightVerification, future)) {
        _inFlightVerification = null;
      }
    }
  }

  Future<bool> _executeStartShift(String driverId) async {
    final startSessionGen = _sessionGeneration;
    final startConnGen = ++_connectivityGeneration;

    _currentNetwork = await _network.getCurrentStatus();
    if (!_currentNetwork.isUsable) {
      await _invalidateOnlineImmediately(
        networkState: _mapNetworkState(_currentNetwork),
        reason: 'start_shift_blocked_offline',
      );
      return false;
    }

    _emitState(
      _state.copyWith(
        driverId: driverId,
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.verifying,
        serverConfirmedOnline: false,
        verifying: true,
        statusMessage: null,
      ),
      logEvent: 'start_shift_verifying',
    );

    final probe = _probeOverride ?? _defaultProbeBackend;
    final result = await probe(onShift: true);

    // Discard late/stale responses if session, connectivity, or shift changed during await!
    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable) {
      _log('start_shift_stale_response_ignored', detail: 'probe=${result.name}');
      return false;
    }

    if (result != BackendProbeResult.confirmed) {
      final backendState = result == BackendProbeResult.unauthorized
          ? BackendReachabilityState.unauthorized
          : BackendReachabilityState.unreachable;
      _emitState(
        _state.copyWith(
          backendState: backendState,
          serverConfirmedOnline: false,
          verifying: false,
          statusMessage: result == BackendProbeResult.unauthorized
              ? 'Session expirée. Reconnectez-vous.'
              : 'Serveur GO212 injoignable.',
        ),
        logEvent: 'start_shift_failed',
        detail: 'probe=${result.name}',
      );
      return false;
    }

    // Server confirmed! Persist shift intent and activate services.
    await _storage.write(AppStorage.keyDutyOnline, 'true');

    // Final generation check after storage write.
    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable) {
      await _storage.write(AppStorage.keyDutyOnline, 'false');
      _log('start_shift_aborted_after_write');
      return false;
    }

    _emitState(
      _state.copyWith(
        driverId: driverId,
        shiftState: DriverShiftState.onShift,
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.confirmed,
        serverConfirmedOnline: true,
        verifying: false,
        lastConfirmedAt: _now().toUtc(),
        statusMessage: null,
      ),
      logEvent: 'start_shift_confirmed',
    );

    await _connectSocket(driverId);
    await _startForegroundGps();
    await _startBackgroundService(appInForeground: true);
    return true;
  }

  /// Explicit working-shift termination (`Terminer mon service`).
  ///
  /// Always succeeds locally even without internet (unless an active mission is running).
  Future<bool> endShift() async {
    final hasActiveMission =
        _store.missions.any((m) => m.status == MissionStatus.active);
    if (hasActiveMission) {
      _log('end_shift_blocked_active_mission');
      return false;
    }

    // Cancel any in-flight activation/revalidation immediately.
    _connectivityGeneration += 1;
    _inFlightVerification = null;

    await _storage.write(AppStorage.keyDutyOnline, 'false');
    _offers.dismissActiveOffer();

    _emitState(
      _state.copyWith(
        shiftState: DriverShiftState.offShift,
        serverConfirmedOnline: false,
        socketState: DriverSocketState.disconnected,
        verifying: false,
        backendState: _currentNetwork.isUsable
            ? BackendReachabilityState.unknown
            : BackendReachabilityState.unreachable,
      ),
      logEvent: 'end_shift',
    );

    await _stopForegroundGps();
    await _stopBackgroundService();
    try {
      await _notifyOffline(reason: 'off_duty');
    } catch (_) {}
    _disconnectSocket();
    return true;
  }

  /// Genuine connectivity + authenticated backend check triggered by `Réessayer`.
  Future<bool> retryConnection() async {
    return revalidate(reason: 'manual_retry');
  }

  /// Revalidates availability on cold start, resume, unlock, reconnect, auth refresh,
  /// or network restoration. Single-flight & generation-guarded.
  Future<bool> revalidate({required String reason}) async {
    if (!_state.authenticated || (_state.driverId?.isEmpty ?? true)) {
      _currentNetwork = await _network.getCurrentStatus();
      _emitState(
        _state.copyWith(
          networkState: _mapNetworkState(_currentNetwork),
          serverConfirmedOnline: false,
          verifying: false,
        ),
        logEvent: 'revalidate_unauthenticated',
        detail: 'reason=$reason',
      );
      return false;
    }

    if (_inFlightVerification != null) {
      _log('revalidate_coalesced_single_flight', detail: 'reason=$reason');
      return _inFlightVerification!;
    }

    final future = _executeRevalidate(reason: reason);
    _inFlightVerification = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightVerification, future)) {
        _inFlightVerification = null;
      }
    }
  }

  Future<bool> _executeRevalidate({required String reason}) async {
    final startSessionGen = _sessionGeneration;
    final startConnGen = ++_connectivityGeneration;
    final onShift = _state.shiftState == DriverShiftState.onShift;
    final driverId = _state.driverId ?? '';

    _currentNetwork = await _network.getCurrentStatus();
    if (!_currentNetwork.isUsable) {
      await _invalidateOnlineImmediately(
        networkState: _mapNetworkState(_currentNetwork),
        reason: 'revalidate_offline_$reason',
      );
      return false;
    }

    _emitState(
      _state.copyWith(
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.verifying,
        serverConfirmedOnline: false,
        verifying: true,
        statusMessage: null,
      ),
      logEvent: 'revalidate_started',
      detail: 'reason=$reason onShift=$onShift',
    );

    final probe = _probeOverride ?? _defaultProbeBackend;
    final result = await probe(onShift: onShift);

    // Discard late/stale responses!
    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable ||
        _state.shiftState !=
            (onShift ? DriverShiftState.onShift : DriverShiftState.offShift)) {
      _log('revalidate_stale_response_ignored', detail: 'reason=$reason');
      return false;
    }

    if (result != BackendProbeResult.confirmed) {
      final backendState = result == BackendProbeResult.unauthorized
          ? BackendReachabilityState.unauthorized
          : BackendReachabilityState.unreachable;
      _emitState(
        _state.copyWith(
          backendState: backendState,
          serverConfirmedOnline: false,
          verifying: false,
          socketState: DriverSocketState.disconnected,
        ),
        logEvent: 'revalidate_failed',
        detail: 'reason=$reason probe=${result.name}',
      );
      if (onShift) {
        _disconnectSocket();
        try {
          await _stopForegroundGps();
        } catch (_) {}
      }
      return false;
    }

    if (!onShift) {
      // Internet + backend healthy, but driver intentionally off shift -> stay Hors service!
      _emitState(
        _state.copyWith(
          networkState: DriverNetworkState.usable,
          backendState: BackendReachabilityState.confirmed,
          serverConfirmedOnline: false,
          verifying: false,
          lastConfirmedAt: _now().toUtc(),
        ),
        logEvent: 'revalidate_ok_off_shift',
        detail: 'reason=$reason',
      );
      await _stopForegroundGps();
      await _stopBackgroundService();
      _disconnectSocket();
      return true;
    }

    _emitState(
      _state.copyWith(
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.confirmed,
        serverConfirmedOnline: true,
        verifying: false,
        lastConfirmedAt: _now().toUtc(),
        statusMessage: null,
      ),
      logEvent: 'revalidate_confirmed_online',
      detail: 'reason=$reason',
    );

    if (driverId.isNotEmpty) {
      await _connectSocket(driverId);
      await _startForegroundGps();
      await _startBackgroundService(appInForeground: true);
    }
    return true;
  }

  /// Updates independent GPS availability badge (never alters network/online status).
  void updateGpsAvailability(DriverGpsAvailability availability) {
    if (_state.gpsAvailability == availability) return;
    _state = _state.copyWith(gpsAvailability: availability);
    _log('gps_availability_changed', detail: 'gps=${availability.wireValue}');
    notifyListeners();
  }

  /// Socket connect alone NEVER forces ONLINE; it triggers authenticated verification
  /// if backend availability is not yet confirmed.
  void handleSocketStateChanged(bool connected) {
    final nextSocket =
        connected ? DriverSocketState.connected : DriverSocketState.disconnected;
    if (_state.socketState == nextSocket && !connected) return;

    if (!connected) {
      if (_state.shiftState == DriverShiftState.onShift && _state.authenticated) {
        if (!_currentNetwork.isUsable) {
          unawaited(_invalidateOnlineImmediately(
            networkState: _mapNetworkState(_currentNetwork),
            reason: 'socket_lost_no_network',
          ));
        } else {
          _emitState(
            _state.copyWith(
              socketState: DriverSocketState.disconnected,
              backendState: BackendReachabilityState.unstable,
              serverConfirmedOnline: false,
            ),
            logEvent: 'socket_disconnected_unstable',
          );
        }
      } else {
        _emitState(
          _state.copyWith(socketState: DriverSocketState.disconnected),
          logEvent: 'socket_disconnected',
        );
      }
      return;
    }

    // Connected at transport level.
    if (!_currentNetwork.isUsable || !_state.authenticated || _state.shiftState != DriverShiftState.onShift) {
      _disconnectSocket();
      _emitState(
        _state.copyWith(
          socketState: DriverSocketState.disconnected,
          serverConfirmedOnline: false,
        ),
        logEvent: 'socket_connect_rejected_not_eligible',
      );
      return;
    }

    _state = _state.copyWith(socketState: DriverSocketState.connected);
    if (_state.backendState != BackendReachabilityState.confirmed) {
      _log('socket_connected_awaiting_server_confirmation');
      notifyListeners();
      unawaited(revalidate(reason: 'socket_reconnect'));
      return;
    }
    notifyListeners();
  }

  void handleHeartbeatResult({
    required bool ok,
    bool unauthorized = false,
  }) {
    if (!_state.authenticated || _state.shiftState != DriverShiftState.onShift) {
      return;
    }
    if (unauthorized) {
      _connectivityGeneration += 1;
      _emitState(
        _state.copyWith(
          backendState: BackendReachabilityState.unauthorized,
          serverConfirmedOnline: false,
          verifying: false,
        ),
        logEvent: 'heartbeat_unauthorized',
      );
      return;
    }
    if (!ok) {
      _emitState(
        _state.copyWith(
          backendState: _currentNetwork.isUsable
              ? BackendReachabilityState.unstable
              : BackendReachabilityState.unreachable,
          serverConfirmedOnline: false,
        ),
        logEvent: 'heartbeat_failed',
      );
      return;
    }
    if (_currentNetwork.isUsable &&
        _state.backendState != BackendReachabilityState.confirmed) {
      _emitState(
        _state.copyWith(
          backendState: BackendReachabilityState.confirmed,
          serverConfirmedOnline: true,
          lastConfirmedAt: _now().toUtc(),
        ),
        logEvent: 'heartbeat_confirmed',
      );
    }
  }

  /// Invalidates all pending requests and wipes availability on logout / session expiry.
  void handleLogout() {
    _sessionGeneration += 1;
    _connectivityGeneration += 1;
    _inFlightVerification = null;
    _emitState(
      DriverAvailabilityState.initial().copyWith(
        networkState: _mapNetworkState(_currentNetwork),
      ),
      logEvent: 'logout_reset',
    );
  }
}
