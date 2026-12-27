import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/auth_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_location_tracker.dart';
import 'package:driver_app/core/services/network_monitor.dart';
import 'package:driver_app/core/state/driver_availability_controller.dart';
import 'package:driver_app/core/state/driver_duty_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/testing.dart';

class _MemStorage extends TokenStorage {
  final Map<String, String> values = {};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

Position _pos(double lat, double lng, DateTime ts) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: ts,
      accuracy: 5.0,
      altitude: 0.0,
      altitudeAccuracy: 1.0,
      heading: 90.0,
      headingAccuracy: 1.0,
      speed: 12.0,
      speedAccuracy: 0.5,
    );

String _jwt(String sub) {
  final h = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final p = base64Url.encode(utf8.encode(jsonEncode({
    'sub': sub,
    'role': 'driver',
    'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
  })));
  return '$h.$p.sig';
}

void main() {
  setUp(() {
    DriverStore.instance.clear();
  });

  test('LocationFreshnessValidator rejects invalid, future, stale, and out-of-order fixes', () {
    final now = DateTime.utc(2026, 12, 27, 14, 0, 0);
    final v = LocationFreshnessValidator();

    expect(v.validate(lat: 0, lng: 0, timestamp: now, now: now).accepted, isFalse);
    expect(v.validate(lat: 99, lng: -7.5, timestamp: now, now: now).accepted, isFalse);
    expect(
      v.validate(lat: 33.57, lng: -7.59, timestamp: now.add(const Duration(seconds: 45)), now: now).reason,
      'future_timestamp',
    );
    expect(
      v.validate(lat: 33.57, lng: -7.59, timestamp: now.subtract(const Duration(seconds: 90)), now: now).reason,
      'stale_timestamp',
    );
    expect(
      v.validate(lat: 33.57, lng: -7.59, timestamp: now.subtract(const Duration(seconds: 10)), now: now).accepted,
      isTrue,
    );
    expect(
      v.validate(lat: 33.58, lng: -7.60, timestamp: now.subtract(const Duration(seconds: 20)), now: now).reason,
      'out_of_order',
    );
    expect(
      v.validate(lat: 33.58, lng: -7.60, timestamp: now, now: now).accepted,
      isTrue,
    );
  });

  test('stale getLastKnownPosition centers map locally but NEVER emits to backend', () async {
    final now = DateTime.utc(2026, 12, 27, 14, 0, 0);
    final ctrl = StreamController<Position>.broadcast();
    final emitted = <DateTime>[];
    final availabilities = <DriverGpsAvailability>[];

    final tracker = DriverLocationTracker(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.always,
      requestPermission: () async => LocationPermission.always,
      getCurrentPosition: ({required desiredAccuracy, timeLimit}) async =>
          throw TimeoutException('no fix'),
      getLastKnownPosition: () async =>
          _pos(33.5731, -7.5898, now.subtract(const Duration(minutes: 10))),
      positionStreamFactory: (_) => ctrl.stream,
      now: () => now,
    );
    tracker.onDriverLocation = ({
      required lat,
      required lng,
      required heading,
      required speed,
      required timestamp,
    }) =>
        emitted.add(timestamp);
    tracker.onGpsAvailabilityChanged = availabilities.add;

    await tracker.startForegroundTracking();
    expect(tracker.currentPosition?.latitude, 33.5731); // kept locally only
    expect(emitted, isEmpty); // NEVER emitted stale position
    expect(tracker.gpsAvailability, DriverGpsAvailability.unavailable);

    await tracker.stopTracking();
    await ctrl.close();
  });

  test('GPS disabled and permission denied report distinct availability with zero emissions', () async {
    var emits = 0;
    final trackerDisabled = DriverLocationTracker(
      isLocationServiceEnabled: () async => false,
      checkPermission: () async => LocationPermission.always,
    );
    trackerDisabled.onDriverLocation = ({required lat, required lng, required heading, required speed, required timestamp}) => emits++;
    await trackerDisabled.startForegroundTracking();
    expect(trackerDisabled.gpsAvailability, DriverGpsAvailability.disabled);
    expect(emits, 0);

    final trackerDenied = DriverLocationTracker(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.deniedForever,
      requestPermission: () async => LocationPermission.deniedForever,
    );
    trackerDenied.onDriverLocation = ({required lat, required lng, required heading, required speed, required timestamp}) => emits++;
    await trackerDenied.startForegroundTracking();
    expect(trackerDenied.gpsAvailability, DriverGpsAvailability.permissionDenied);
    expect(emits, 0);
  });

  test('goOffline during network loss persists off-duty, stops services, and never restarts on sync', () async {
    final storage = _MemStorage();
    final events = <String>[];
    final avail = DriverAvailabilityController(
      tokenStorage: storage,
      driverStore: DriverStore.instance,
      networkMonitor: NetworkMonitor(
        readSnapshot: () async => NetworkSnapshot.wifiUsable,
        updates: const Stream.empty(),
      ),
      probeBackend: ({
        required onShift,
        required forceNewSession,
        presenceSessionId,
      }) async =>
          const BackendLeaseResult.confirmed(),
      connectSocket: (id) async => events.add('connect:$id'),
      notifyOffline: ({required reason}) async {
        events.add('notifyOffline:$reason');
        throw Exception('airplane mode');
      },
      disconnectSocket: () => events.add('disconnect'),
      startForegroundGps: () async => events.add('startGps'),
      stopForegroundGps: () async => events.add('stopGps'),
      startBackgroundService: ({bool appInForeground = true}) async {
        events.add('startBg');
        return true;
      },
      stopBackgroundService: () async => events.add('stopBg'),
    );
    await avail.initialize();
    await avail.restoreAuthenticatedSession(
      driverId: 'drv-1',
      persistedOnShift: false,
    );
    final coordinator = DriverDutyCoordinator(availabilityController: avail);

    expect(await coordinator.startShift('drv-1'), isTrue);
    expect(storage.values[AppStorage.keyDutyOnline], 'true');
    events.clear();

    final ok = await coordinator.goOffline();
    expect(ok, isTrue);
    expect(storage.values[AppStorage.keyDutyOnline], 'false');
    expect(DriverStore.instance.isOnline, isFalse);
    expect(events, ['stopGps', 'stopBg', 'notifyOffline:off_duty', 'disconnect']);

    // Connectivity returns / app restarts -> must NOT restart tracking!
    events.clear();
    await coordinator.syncDutyOnStartup('drv-1');
    expect(events, ['stopGps', 'stopBg', 'disconnect']);
    avail.dispose();
  });

  test('logout while disconnected notifies best-effort and wipes session without hanging', () async {
    final storage = _MemStorage()
      ..values[AppStorage.keyAccessToken] = _jwt('drv-x')
      ..values[AppStorage.keyRefreshToken] = 'ref-x'
      ..values[AppStorage.keyDutyOnline] = 'true'
      ..values[AppStorage.keyActiveDriverId] = 'drv-x';
    final callLog = <String>[];

    final failingClient = DriverApiClient(
      httpClient: MockClient((_) async => throw Exception('offline')),
      tokenStorage: storage,
    );

    final repo = AuthRepository(
      apiClient: failingClient,
      tokenStorage: storage,
      notifyOffline: ({required reason}) async {
        callLog.add('offline:$reason');
        throw Exception('offline');
      },
      stopBackgroundWork: () async => callLog.add('stopBg'),
      stopLocationTracking: () async => callLog.add('stopGps'),
      disconnectSocket: () => callLog.add('disconnect'),
      onAvailabilityLogout: () => callLog.add('availabilityLogout'),
    );

    await repo.logout();
    expect(callLog, containsAll(['offline:logout', 'stopBg', 'stopGps', 'disconnect']));
    expect(storage.values.containsKey(AppStorage.keyAccessToken), isFalse);
    expect(storage.values.containsKey(AppStorage.keyDutyOnline), isFalse);
    expect(DriverStore.instance.isOnline, isFalse);
  });
}
