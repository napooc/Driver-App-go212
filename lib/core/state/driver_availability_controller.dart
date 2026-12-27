import 'dart:async';
import 'dart:convert';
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

/// Result returned by an authenticated GO212 D1.6.2 presence lease handshake.
enum BackendProbeStatus {
  confirmed,
  presenceUnsupported, // HTTP 404 — NEVER treated as confirmed online!
  revoked, // HTTP 409 SESSION_REVOKED
  unreachable,
  unauthorized,
}

class BackendLeaseResult {
  const BackendLeaseResult({
    required this.status,
    this.presenceSessionId,
    this.presenceMode,
    this.unstableAt,
    this.leaseExpiresAt,
  });

  const BackendLeaseResult.confirmed({
    this.presenceSessionId = 'test-lease-sid',
    this.presenceMode = 'confirmed_lease',
    this.unstableAt,
    this.leaseExpiresAt,
  }) : status = BackendProbeStatus.confirmed;

  const BackendLeaseResult.presenceUnsupported()
      : status = BackendProbeStatus.presenceUnsupported,
        presenceSessionId = null,
        presenceMode = null,
        unstableAt = null,
        leaseExpiresAt = null;

  const BackendLeaseResult.revoked()
      : status = BackendProbeStatus.revoked,
        presenceSessionId = null,
        presenceMode = null,
        unstableAt = null,
        leaseExpiresAt = null;

  const BackendLeaseResult.unreachable()
      : status = BackendProbeStatus.unreachable,
        presenceSessionId = null,
        presenceMode = null,
        unstableAt = null,
        leaseExpiresAt = null;

  const BackendLeaseResult.unauthorized()
      : status = BackendProbeStatus.unauthorized,
        presenceSessionId = null,
        presenceMode = null,
        unstableAt = null,
        leaseExpiresAt = null;

  final BackendProbeStatus status;
  final String? presenceSessionId;
  final String? presenceMode;
  final DateTime? unstableAt;
  final DateTime? leaseExpiresAt;
}

/// Centralized, UI-agnostic single source of truth for automatic driver presence.
///
/// Phase D1.6.2 guarantees:
/// - Strict expiring presence lease (5s heartbeat / 10s unstable / 15s offline).
/// - HTTP 404 from heartbeat endpoint NEVER confirms `En ligne` (`presenceUnsupported`).
/// - Local 1s lease expiry watchdog degrades UI automatically even without OS callback.
/// - `GET /api/v1/auth/driver/me` alone is NEVER accepted as operational availability.
/// - Startup revalidation deduplicates duplicate calls within 3s (zero flicker).
/// - Session-generation + connectivity-generation guards discard late responses.
/// - Ending shift / logout / task removal clears lease and halts all tracking immediately.
class DriverAvailabilityController extends ChangeNotifier {
  DriverAvailabilityController({
    TokenStorage? tokenStorage,
    DriverStore? driverStore,
    MissionOfferCoordinator? offerCoordinator,
    NetworkMonitor? networkMonitor,
    Future<BackendLeaseResult> Function({
      required bool onShift,
      required bool forceNewSession,
      String? presenceSessionId,
    })? probeBackend,
    Future<void> Function(String driverId)? connectSocket,
    void Function(String? sessionId)? setSocketSessionId,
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
        _setSocketSessionId = setSocketSessionId ??
            DriverSocketService.instance.setPresenceSessionId,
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
  final Future<BackendLeaseResult> Function({
    required bool onShift,
    required bool forceNewSession,
    String? presenceSessionId,
  })? _probeOverride;
  final Future<void> Function(String driverId) _connectSocket;
  final void Function(String? sessionId) _setSocketSessionId;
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
  Timer? _leaseWatchdog;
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

  /// Starts real-time OS network monitoring + 1s local lease expiry watchdog.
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

    _leaseWatchdog?.cancel();
    _leaseWatchdog = Timer.periodic(
      const Duration(seconds: 1),
      (_) => evaluateLeaseExpiry(),
    );
  }

  /// Evaluates client-side expiry against server-issued lease timestamps.
  /// Public for deterministic unit testing.
  void evaluateLeaseExpiry({DateTime? nowOverride}) {
    if (!_state.authenticated || _state.shiftState != DriverShiftState.onShift) {
      return;
    }
    final leaseExp = _state.leaseExpiresAt;
    if (leaseExp == null) return;
    final current = (nowOverride ?? _now()).toUtc();
    if (!current.isBefore(leaseExp.toUtc())) {
      if (_state.serverConfirmedOnline ||
          _state.backendState != BackendReachabilityState.unreachable) {
        _offers.dismissActiveOffer();
        _emitState(
          _state.copyWith(
            backendState: BackendReachabilityState.unreachable,
            serverConfirmedOnline: false,
            verifying: false,
            statusMessage: 'Le délai de connexion a expiré. Vérification requise.',
          ),
          logEvent: 'client_lease_expired',
        );
        _disconnectSocket();
      }
      return;
    }

    final unstableAt = _state.unstableAt;
    if (unstableAt != null &&
        !current.isBefore(unstableAt.toUtc()) &&
        _state.backendState == BackendReachabilityState.confirmed) {
      _emitState(
        _state.copyWith(
          backendState: BackendReachabilityState.unstable,
          serverConfirmedOnline: false,
        ),
        logEvent: 'client_lease_unstable',
      );
    }
  }

  @override
  void dispose() {
    _leaseWatchdog?.cancel();
    _leaseWatchdog = null;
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
      unawaited(_invalidateOnlineImmediately(
        networkState: _mapNetworkState(snapshot),
        reason: snapshot.hasInterface
            ? 'network_interface_without_internet'
            : 'network_lost',
      ));
      return;
    }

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
      unawaited(revalidate(reason: 'network_restored', forceNewSession: true));
    } else {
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
    bool presenceUnsupported = false,
    String? message,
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
        presenceUnsupported: presenceUnsupported,
        statusMessage: message ?? 'Vérifiez votre connexion Internet.',
      ),
      logEvent: reason,
    );

    _disconnectSocket();
    try {
      await _stopForegroundGps();
    } catch (_) {}
  }

  Future<void> _clearStoredLease() async {
    _setSocketSessionId(null);
    try {
      await _storage.delete(AppStorage.keyPresenceSessionId);
      await _storage.delete(AppStorage.keyLeaseExpiresAt);
    } catch (_) {}
  }

  Future<void> _persistLease(BackendLeaseResult res) async {
    final sid = res.presenceSessionId;
    if (sid != null && sid.isNotEmpty) {
      _setSocketSessionId(sid);
      await _storage.write(AppStorage.keyPresenceSessionId, sid);
    }
    if (res.leaseExpiresAt != null) {
      await _storage.write(
        AppStorage.keyLeaseExpiresAt,
        res.leaseExpiresAt!.toUtc().toIso8601String(),
      );
    }
  }

  /// Strict D1.6.2 presence lease probe.
  ///
  /// - When [onShift] is true: `POST /api/v1/drivers/presence/heartbeat` MUST return 200
  ///   with a valid server-issued lease (`presenceSessionId`). HTTP 404 is REJECTED as
  ///   `presenceUnsupported` (NEVER treated as online!).
  /// - When [onShift] is false: checks `GET /api/v1/auth/driver/me` only (never starts shift/GPS).
  Future<BackendLeaseResult> _defaultProbeBackend({
    required bool onShift,
    required bool forceNewSession,
    String? presenceSessionId,
  }) async {
    try {
      final token = await _storage.getAccessToken();
      if (token == null || token.isEmpty) {
        return const BackendLeaseResult.unauthorized();
      }

      if (!onShift) {
        final meRes = await DriverApiClient.instance.get(
          '/api/v1/auth/driver/me',
          timeout: const Duration(seconds: 5),
        );
        if (meRes.statusCode == 401 || meRes.statusCode == 403) {
          return const BackendLeaseResult.unauthorized();
        }
        if (meRes.statusCode != 200) {
          return const BackendLeaseResult.unreachable();
        }
        return const BackendLeaseResult.confirmed(
          presenceSessionId: null,
          presenceMode: null,
        );
      }

      final beatRes = await DriverApiClient.instance.post(
        '/api/v1/drivers/presence/heartbeat',
        body: {
          'dutyStatus': 'on_duty',
          'gpsStatus': _state.gpsAvailability.wireValue,
          'source': forceNewSession ? 'app_handshake' : 'app_verify',
          'forceNewSession': forceNewSession,
          if (presenceSessionId != null && presenceSessionId.isNotEmpty)
            'presenceSessionId': presenceSessionId,
        },
        timeout: const Duration(seconds: 4),
      );

      if (beatRes.statusCode == 404) {
        // CRITICAL: Never accept 404 as confirmed operational presence!
        return const BackendLeaseResult.presenceUnsupported();
      }
      if (beatRes.statusCode == 409) {
        return const BackendLeaseResult.revoked();
      }
      if (beatRes.statusCode == 401 || beatRes.statusCode == 403) {
        return const BackendLeaseResult.unauthorized();
      }
      if (beatRes.statusCode != 200) {
        return const BackendLeaseResult.unreachable();
      }

      final decoded = jsonDecode(beatRes.body);
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! Map) {
        return const BackendLeaseResult.unreachable();
      }
      final sid = data['presenceSessionId']?.toString() ?? '';
      if (sid.isEmpty || data['connectionStatus']?.toString() != 'online') {
        return const BackendLeaseResult.presenceUnsupported();
      }
      final nowUtc = _now().toUtc();
      return BackendLeaseResult(
        status: BackendProbeStatus.confirmed,
        presenceSessionId: sid,
        presenceMode: data['presenceMode']?.toString() ?? 'confirmed_lease',
        unstableAt: DateTime.tryParse(data['unstableAt']?.toString() ?? '') ??
            nowUtc.add(const Duration(seconds: 10)),
        leaseExpiresAt:
            DateTime.tryParse(data['leaseExpiresAt']?.toString() ?? '') ??
                nowUtc.add(const Duration(seconds: 15)),
      );
    } catch (_) {
      return const BackendLeaseResult.unreachable();
    }
  }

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
        serverConfirmedOnline: false, // NEVER restore ONLINE from storage!
        gpsAvailability: _state.gpsAvailability,
        hasActiveMission:
            _store.missions.any((m) => m.status == MissionStatus.active),
        verifying: _currentNetwork.isUsable && persistedOnShift,
      ),
      logEvent: 'session_restored',
      detail: 'persistedOnShift=$persistedOnShift',
    );

    if (!persistedOnShift) {
      await _clearStoredLease();
      await _stopForegroundGps();
      await _stopBackgroundService();
      _disconnectSocket();
      return;
    }

    // Reopening always requests a fresh server-issued presence lease handshake.
    await revalidate(reason: 'cold_start', forceNewSession: true);
  }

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
        presenceUnsupported: false,
        statusMessage: null,
      ),
      logEvent: 'start_shift_verifying',
    );

    final probe = _probeOverride ?? _defaultProbeBackend;
    final res = await probe(onShift: true, forceNewSession: true);

    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable) {
      _log('start_shift_stale_response_ignored', detail: 'probe=${res.status.name}');
      return false;
    }

    if (res.status != BackendProbeStatus.confirmed) {
      await _applyProbeFailure(res, logEvent: 'start_shift_failed');
      return false;
    }

    await _storage.write(AppStorage.keyDutyOnline, 'true');
    await _persistLease(res);

    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable) {
      await _storage.write(AppStorage.keyDutyOnline, 'false');
      await _clearStoredLease();
      _log('start_shift_aborted_after_write');
      return false;
    }

    final nowUtc = _now().toUtc();
    _emitState(
      _state.copyWith(
        driverId: driverId,
        shiftState: DriverShiftState.onShift,
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.confirmed,
        serverConfirmedOnline: true,
        verifying: false,
        presenceUnsupported: false,
        lastConfirmedAt: nowUtc,
        presenceSessionId: res.presenceSessionId,
        presenceMode: res.presenceMode,
        unstableAt: res.unstableAt ?? nowUtc.add(const Duration(seconds: 10)),
        leaseExpiresAt:
            res.leaseExpiresAt ?? nowUtc.add(const Duration(seconds: 15)),
        statusMessage: null,
      ),
      logEvent: 'start_shift_confirmed',
    );

    await _connectSocket(driverId);
    await _startForegroundGps();
    await _startBackgroundService(appInForeground: true);
    return true;
  }

  Future<void> _applyProbeFailure(
    BackendLeaseResult res, {
    required String logEvent,
    String? detail,
  }) async {
    final isUnsupported = res.status == BackendProbeStatus.presenceUnsupported;
    final isUnauth = res.status == BackendProbeStatus.unauthorized;
    final isRevoked = res.status == BackendProbeStatus.revoked;

    final nextBackend = isUnauth || isRevoked
        ? BackendReachabilityState.unauthorized
        : BackendReachabilityState.unreachable;
    final msg = isUnsupported
        ? 'Service de présence temps réel indisponible (mise à jour serveur requise).'
        : isUnauth
            ? 'Session expirée. Reconnectez-vous.'
            : isRevoked
                ? 'Votre session de présence a expiré. Veuillez réessayer.'
                : 'Serveur GO212 injoignable.';

    if (isRevoked || isUnauth) {
      await _clearStoredLease();
    }
    _offers.dismissActiveOffer();
    _emitState(
      _state.copyWith(
        backendState: nextBackend,
        socketState: DriverSocketState.disconnected,
        serverConfirmedOnline: false,
        verifying: false,
        presenceUnsupported: isUnsupported,
        statusMessage: msg,
      ),
      logEvent: logEvent,
      detail: 'probe=${res.status.name}${detail != null ? ' $detail' : ''}',
    );
  }

  Future<bool> endShift() async {
    final hasActiveMission =
        _store.missions.any((m) => m.status == MissionStatus.active);
    if (hasActiveMission) {
      _log('end_shift_blocked_active_mission');
      return false;
    }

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
        presenceSessionId: null,
        unstableAt: null,
        leaseExpiresAt: null,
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
    await _clearStoredLease();
    _disconnectSocket();
    return true;
  }

  Future<bool> retryConnection() =>
      revalidate(reason: 'manual_retry', forceNewSession: true);

  Future<bool> revalidate({
    required String reason,
    bool forceNewSession = false,
  }) async {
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

    // Deduplicate redundant startup checks within 3s of a confirmed handshake (zero flicker).
    if (reason == 'sync_duty_startup' &&
        _state.serverConfirmedOnline &&
        _state.lastConfirmedAt != null &&
        _now().toUtc().difference(_state.lastConfirmedAt!.toUtc()) <
            const Duration(seconds: 3)) {
      _log('revalidate_deduped_recent_confirm', detail: 'reason=$reason');
      return true;
    }

    if (_inFlightVerification != null) {
      _log('revalidate_coalesced_single_flight', detail: 'reason=$reason');
      return _inFlightVerification!;
    }

    final future = _executeRevalidate(
      reason: reason,
      forceNewSession: forceNewSession,
    );
    _inFlightVerification = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightVerification, future)) {
        _inFlightVerification = null;
      }
    }
  }

  Future<bool> _executeRevalidate({
    required String reason,
    required bool forceNewSession,
  }) async {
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
        presenceUnsupported: false,
        statusMessage: null,
      ),
      logEvent: 'revalidate_started',
      detail: 'reason=$reason onShift=$onShift',
    );

    final probe = _probeOverride ?? _defaultProbeBackend;
    final res = await probe(
      onShift: onShift,
      forceNewSession: forceNewSession,
      presenceSessionId: _state.presenceSessionId,
    );

    if (startSessionGen != _sessionGeneration ||
        startConnGen != _connectivityGeneration ||
        !_state.authenticated ||
        !_currentNetwork.isUsable ||
        _state.shiftState !=
            (onShift ? DriverShiftState.onShift : DriverShiftState.offShift)) {
      _log('revalidate_stale_response_ignored', detail: 'reason=$reason');
      return false;
    }

    if (res.status != BackendProbeStatus.confirmed) {
      await _applyProbeFailure(
        res,
        logEvent: 'revalidate_failed',
        detail: 'reason=$reason',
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
      _emitState(
        _state.copyWith(
          networkState: DriverNetworkState.usable,
          backendState: BackendReachabilityState.confirmed,
          serverConfirmedOnline: false,
          verifying: false,
          lastConfirmedAt: _now().toUtc(),
          presenceUnsupported: false,
          statusMessage: null,
        ),
        logEvent: 'revalidate_ok_off_shift',
        detail: 'reason=$reason',
      );
      await _clearStoredLease();
      await _stopForegroundGps();
      await _stopBackgroundService();
      _disconnectSocket();
      return true;
    }

    await _persistLease(res);
    final nowUtc = _now().toUtc();
    _emitState(
      _state.copyWith(
        networkState: DriverNetworkState.usable,
        backendState: BackendReachabilityState.confirmed,
        serverConfirmedOnline: true,
        verifying: false,
        presenceUnsupported: false,
        lastConfirmedAt: nowUtc,
        presenceSessionId: res.presenceSessionId,
        presenceMode: res.presenceMode,
        unstableAt: res.unstableAt ?? nowUtc.add(const Duration(seconds: 10)),
        leaseExpiresAt:
            res.leaseExpiresAt ?? nowUtc.add(const Duration(seconds: 15)),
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

  void updateGpsAvailability(DriverGpsAvailability availability) {
    if (_state.gpsAvailability == availability) return;
    _state = _state.copyWith(gpsAvailability: availability);
    _log('gps_availability_changed', detail: 'gps=${availability.wireValue}');
    notifyListeners();
  }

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

    if (!_currentNetwork.isUsable ||
        !_state.authenticated ||
        _state.shiftState != DriverShiftState.onShift) {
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
      unawaited(revalidate(reason: 'socket_reconnect', forceNewSession: true));
      return;
    }
    notifyListeners();
  }

  void handleHeartbeatResult({
    required bool ok,
    bool unauthorized = false,
    bool revoked = false,
    String? presenceSessionId,
    DateTime? unstableAt,
    DateTime? leaseExpiresAt,
  }) {
    if (!_state.authenticated || _state.shiftState != DriverShiftState.onShift) {
      return;
    }
    if (unauthorized || revoked) {
      _connectivityGeneration += 1;
      unawaited(_clearStoredLease());
      _offers.dismissActiveOffer();
      _emitState(
        _state.copyWith(
          backendState: BackendReachabilityState.unauthorized,
          serverConfirmedOnline: false,
          verifying: false,
          presenceSessionId: null,
          unstableAt: null,
          leaseExpiresAt: null,
          statusMessage: revoked
              ? 'Session de présence révoquée. Veuillez réessayer.'
              : 'Session expirée. Reconnectez-vous.',
        ),
        logEvent: revoked ? 'heartbeat_revoked' : 'heartbeat_unauthorized',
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

    if (_currentNetwork.isUsable) {
      final nowUtc = _now().toUtc();
      _emitState(
        _state.copyWith(
          backendState: BackendReachabilityState.confirmed,
          serverConfirmedOnline: true,
          lastConfirmedAt: nowUtc,
          presenceSessionId: presenceSessionId ?? _state.presenceSessionId,
          unstableAt: unstableAt ?? nowUtc.add(const Duration(seconds: 10)),
          leaseExpiresAt:
              leaseExpiresAt ?? nowUtc.add(const Duration(seconds: 15)),
        ),
      );
    }
  }

  void handleLogout() {
    _sessionGeneration += 1;
    _connectivityGeneration += 1;
    _inFlightVerification = null;
    unawaited(_clearStoredLease());
    _emitState(
      DriverAvailabilityState.initial().copyWith(
        networkState: _mapNetworkState(_currentNetwork),
      ),
      logEvent: 'logout_reset',
    );
  }
}
