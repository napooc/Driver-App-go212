import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/auth_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/background_location_service.dart'
    hide callbackDispatcher;
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:driver_app/main.dart' as main_entry;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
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

String _fakeJwt({required String sub, String role = 'driver', int? exp}) {
  final h = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final p = base64Url.encode(utf8.encode(jsonEncode({
    'sub': sub,
    'role': role,
    'exp': exp ??
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000,
  })));
  return '$h.$p.sig';
}

Mission _mission(String id, ServiceType service) => Mission(
      id: id,
      service: service,
      clientName: 'Client',
      clientPhone: '0600000000',
      pickupAddress: 'A',
      destinationAddress: 'B',
      scheduledTime: DateTime.utc(2026, 12, 27),
      price: 50,
      distance: 1,
      estimatedMinutes: 5,
      status: MissionStatus.active,
      currentStep: DeliveryStep.accepted,
    );

void main() {
  setUp(() {
    DriverStore.instance.clear();
    MissionOfferCoordinator.instance.clearAll();
  });

  test('logout unregisters FCM before backend logout and wipes all driver state',
      () async {
    final callOrder = <String>[];
    final storage = _MemStorage()
      ..values[AppStorage.keyAccessToken] = _fakeJwt(sub: 'drv-a')
      ..values[AppStorage.keyRefreshToken] = 'ref-a'
      ..values[AppStorage.keyShownBookingIds] = 'gw:1,ge:2'
      ..values[AppStorage.keyDutyOnline] = 'true'
      ..values[AppStorage.keyActiveDriverId] = 'drv-a'
      ..values[AppStorage.keySavedPass] = 'legacy';

    DriverStore.instance.setDriverInfo(id: 'drv-a', name: 'A', phone: '0600');
    DriverStore.instance.addMission(_mission('m-a', ServiceType.goWash));
    MissionOfferCoordinator.instance.markGoWashAccepted('m-a');

    var activeDismissed = false;
    MissionOfferCoordinator.instance.registerActiveOffer(
      service: 'gowash',
      id: 'm-offer',
      onDismiss: () => activeDismissed = true,
    );

    final mock = MockClient((req) async {
      callOrder.add('${req.method} ${req.url.path}');
      return http.Response(jsonEncode({'success': true}), 200);
    });

    final repo = AuthRepository(
      apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
      tokenStorage: storage,
      readFcmToken: () async => 'fcm-token-a',
      deleteFcmDeviceToken: () async => callOrder.add('deleteFcm'),
      stopBackgroundWork: () async => callOrder.add('stopBg'),
      stopLocationTracking: () async => callOrder.add('stopGps'),
      disconnectSocket: () => callOrder.add('disconnectSocket'),
      clearGeocodingCache: () => callOrder.add('clearGeo'),
      clearLocalNotifications: () async => callOrder.add('clearNotif'),
      clearPendingOffers: () => callOrder.add('clearPending'),
      onAvailabilityLogout: () => callOrder.add('availabilityLogout'),
    );

    await repo.logout();

    final unregIdx =
        callOrder.indexOf('DELETE /api/v1/notifications/unregister-token');
    final logoutIdx = callOrder.indexOf('POST /api/v1/auth/logout');
    expect(unregIdx, isNonNegative);
    expect(logoutIdx, greaterThan(unregIdx));
    expect(callOrder, containsAll([
      'deleteFcm',
      'stopBg',
      'stopGps',
      'disconnectSocket',
      'clearGeo',
      'clearNotif',
      'clearPending',
    ]));

    expect(activeDismissed, isTrue);
    expect(DriverStore.instance.driverId, isNull);
    expect(DriverStore.instance.missions, isEmpty);
    expect(MissionOfferCoordinator.instance.isGoWashAccepted('m-a'), isFalse);
    expect(storage.values.containsKey(AppStorage.keyAccessToken), isFalse);
    expect(storage.values.containsKey(AppStorage.keyRefreshToken), isFalse);
    expect(storage.values.containsKey(AppStorage.keyShownBookingIds), isFalse);
    expect(storage.values.containsKey(AppStorage.keyDutyOnline), isFalse);
    expect(storage.values.containsKey(AppStorage.keyActiveDriverId), isFalse);
    expect(storage.values.containsKey(AppStorage.keySavedPass), isFalse);
  });

  test('switching directly to Driver B login wipes Driver A state completely',
      () async {
    final storage = _MemStorage()
      ..values[AppStorage.keyAccessToken] = _fakeJwt(sub: 'drv-a')
      ..values[AppStorage.keyActiveDriverId] = 'drv-a'
      ..values[AppStorage.keyShownBookingIds] = 'gw:old-1';

    DriverStore.instance.setDriverInfo(id: 'drv-a', name: 'Old', phone: '0601');
    DriverStore.instance.addMission(_mission('old-m', ServiceType.goEat));
    MissionOfferCoordinator.instance.markGoEatShown('old-offer');

    var geoCleared = false;
    var socketDisconnected = false;
    var bgStopped = false;
    var gpsStopped = false;

    final mock = MockClient((req) async => http.Response(
          jsonEncode({
            'data': {
              'access_token': _fakeJwt(sub: 'drv-b'),
              'refresh_token': 'ref-b',
              'user': {'id': 'drv-b', 'name': 'New Driver', 'phone': '0602'},
            },
          }),
          200,
        ));

    final repo = AuthRepository(
      apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
      tokenStorage: storage,
      stopBackgroundWork: () async => bgStopped = true,
      stopLocationTracking: () async => gpsStopped = true,
      disconnectSocket: () => socketDisconnected = true,
      clearGeocodingCache: () => geoCleared = true,
      onSessionRestored: ({required driverId, required persistedOnShift}) async {},
      onAvailabilityLogout: () {},
    );

    final res = await repo.login(
      phone: '0602',
      password: 'secret',
      rememberPhone: false,
    );

    expect(res.success, isTrue);
    expect(bgStopped, isTrue);
    expect(gpsStopped, isTrue);
    expect(socketDisconnected, isTrue);
    expect(geoCleared, isTrue);
    expect(DriverStore.instance.driverId, 'drv-b');
    expect(DriverStore.instance.missions, isEmpty);
    expect(MissionOfferCoordinator.instance.isGoEatShown('old-offer'), isFalse);
    expect(storage.values[AppStorage.keyActiveDriverId], 'drv-b');
    // Auth alone MUST NEVER start working shift or GPS tracking.
    expect(storage.values[AppStorage.keyDutyOnline], 'false');
    expect(storage.values.containsKey(AppStorage.keyShownBookingIds), isFalse);
    expect(storage.values.containsKey(AppStorage.keySavedPass), isFalse);
  });

  test('invalidateSession prevents stale in-flight refresh from overwriting tokens',
      () async {
    final storage = _MemStorage()
      ..values[AppStorage.keyAccessToken] = 'old-access'
      ..values[AppStorage.keyRefreshToken] = 'old-refresh';

    final gate = Completer<void>();
    var expiredCalls = 0;

    final mock = MockClient((req) async {
      await gate.future;
      return http.Response(
        jsonEncode({
          'data': {'access_token': 'stale-driver-a-token'},
        }),
        200,
      );
    });

    final client = DriverApiClient(
      httpClient: mock,
      tokenStorage: storage,
      onSessionExpired: () => expiredCalls++,
    );

    final refreshFuture = client.refreshSession();
    // Simulate logout + Driver B login while Driver A refresh is in flight.
    client.invalidateSession();
    await storage.saveTokens(
      accessToken: 'driver-b-token',
      refreshToken: 'driver-b-refresh',
    );
    gate.complete();

    final ok = await refreshFuture;
    expect(ok, isFalse);
    expect(expiredCalls, 0);
    expect(await storage.getAccessToken(), 'driver-b-token');
  });

  test('AppStorage uses v10 crash-resistant migration bridge without resetOnError',
      () {
    final map = AppStorage.androidOptions.toMap();
    expect(map['migrateOnAlgorithmChange'], 'true');
    expect(map['migrateWithBackup'], 'true');
    expect(map['resetOnError'], 'false');
    expect(map['encryptedSharedPreferences'], 'false');
    expect(map['keyCipherAlgorithm'], 'RSA_ECB_OAEPwithSHA_256andMGF1Padding');
    expect(map['storageCipherAlgorithm'], 'AES_GCM_NoPadding');
  });

  test('legacy pre-D1 upgrade compatibility shims and task cleanup stay wired',
      () {
    expect(
      kLegacyPeriodicWorkUniqueNames,
      containsAll(['go212-booking-check', 'go212_driver_location']),
    );
    expect(main_entry.onStart, isA<Function>());
    expect(main_entry.callbackDispatcher, isA<Function>());
  });
}
