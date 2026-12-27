import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/background_location_service.dart';
import 'package:driver_app/core/services/driver_location_tracker.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';

/// UI-agnostic coordinator owning driver on-duty / off-duty transitions across
/// persistence, Socket.IO, foreground GPS stream, and background location FGS.
class DriverDutyCoordinator {
  DriverDutyCoordinator({
    TokenStorage? tokenStorage,
    DriverStore? driverStore,
    MissionOfferCoordinator? offerCoordinator,
    Future<void> Function(String driverId)? connectSocket,
    Future<void> Function({required String reason})? notifyOffline,
    void Function()? disconnectSocket,
    Future<void> Function()? startForegroundGps,
    Future<void> Function()? stopForegroundGps,
    Future<bool> Function({bool appInForeground})? startBackgroundService,
    Future<void> Function()? stopBackgroundService,
  })  : _storage = tokenStorage ?? AppStorage.tokens,
        _store = driverStore ?? DriverStore.instance,
        _offers = offerCoordinator ?? MissionOfferCoordinator.instance,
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
            stopBackgroundService ?? BackgroundLocationService.instance.stop;

  static final DriverDutyCoordinator instance = DriverDutyCoordinator();

  final TokenStorage _storage;
  final DriverStore _store;
  final MissionOfferCoordinator _offers;
  final Future<void> Function(String driverId) _connectSocket;
  final Future<void> Function({required String reason}) _notifyOffline;
  final void Function() _disconnectSocket;
  final Future<void> Function() _startForegroundGps;
  final Future<void> Function() _stopForegroundGps;
  final Future<bool> Function({bool appInForeground}) _startBackgroundService;
  final Future<void> Function() _stopBackgroundService;

  /// Places driver on duty and starts socket + single GPS stream + location FGS.
  Future<bool> activateOnlineDuty(String driverId) async {
    if (driverId.isEmpty) return false;
    await _storage.write(AppStorage.keyDutyOnline, 'true');
    _store.setOnline(true);
    await _connectSocket(driverId);
    await _startForegroundGps();
    await _startBackgroundService(appInForeground: true);
    return true;
  }

  /// Places driver off duty unless an active mission is in progress.
  Future<bool> goOffline() async {
    final hasActiveMission =
        _store.missions.any((m) => m.status == MissionStatus.active);
    if (hasActiveMission) return false;

    await _storage.write(AppStorage.keyDutyOnline, 'false');
    _store.setOnline(false);
    _offers.dismissActiveOffer();
    await _stopForegroundGps();
    await _stopBackgroundService();
    // Best-effort immediate offline notification; never blocks when disconnected.
    try {
      await _notifyOffline(reason: 'off_duty');
    } catch (_) {}
    _disconnectSocket();
    return true;
  }

  /// Aligns running services with persisted duty status on app boot.
  Future<void> syncDutyOnStartup(String driverId) async {
    if (driverId.isEmpty) return;
    if (_store.isOnline) {
      await activateOnlineDuty(driverId);
    } else {
      await _stopForegroundGps();
      await _stopBackgroundService();
      _disconnectSocket();
    }
  }
}
