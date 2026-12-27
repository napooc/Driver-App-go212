import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/offer_expiry_controller.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/mission_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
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

void main() {
  setUp(() {
    DriverStore.instance.clear();
    MissionOfferCoordinator.instance.clearAll();
  });

  test('concurrent acceptGoWash and acceptGoEat send only ONE HTTP request each',
      () async {
    final storage = _MemStorage()..values[AppStorage.keyAccessToken] = 'tok';
    var washHits = 0;
    var eatHits = 0;
    final gate = Completer<void>();

    final mock = MockClient((req) async {
      await gate.future;
      if (req.url.path.contains('/gowash/')) {
        washHits++;
        return http.Response(jsonEncode({'success': true}), 200);
      }
      if (req.url.path.contains('/goeat/')) {
        eatHits++;
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('{}', 404);
    });

    final repo = MissionRepository(
      apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
    );

    final fWash1 = repo.acceptGoWash({'bookingId': 'gw-1', 'price': 80});
    final fWash2 = repo.acceptGoWash({'bookingId': 'gw-1', 'price': 80});
    final fEat1 = repo.acceptGoEat({'orderId': 'ge-1', 'total': 45});
    final fEat2 = repo.acceptGoEat({'orderId': 'ge-1', 'total': 45});

    gate.complete();
    final results = await Future.wait([fWash1, fWash2, fEat1, fEat2]);

    expect(washHits, 1);
    expect(eatHits, 1);
    expect(results.every((r) => r.success), isTrue);
  });

  test('OfferExpiryController adjusts for device clock skew using serverNow',
      () {
    // Server says now is 12:00:00Z and offer expires at 12:00:25Z (25s left).
    // Local device clock is skewed +120s ahead (12:02:00Z).
    final localStart = DateTime.utc(2026, 12, 27, 12, 2, 0);
    final ctrl = OfferExpiryController(
      data: {
        'offerExpiresAt': '2026-12-27T12:00:25Z',
        'serverNow': '2026-12-27T12:00:00Z',
      },
      now: () => localStart,
      onAccept: () {},
      onReject: () {},
    );
    expect(ctrl.remainingSeconds, 25);
    expect(ctrl.isPreExpired, isFalse);
    ctrl.dispose();

    // Local device clock is skewed -120s behind (11:58:00Z).
    final behindStart = DateTime.utc(2026, 12, 27, 11, 58, 0);
    final ctrl2 = OfferExpiryController(
      data: {
        'offerExpiresAt': '2026-12-27T12:00:20Z',
        'serverTime': '2026-12-27T12:00:00Z',
      },
      now: () => behindStart,
      onAccept: () {},
      onReject: () {},
    );
    expect(ctrl2.remainingSeconds, 20);
    ctrl2.dispose();
  });

  test('OfferExpiryController honors relative server TTL keys', () {
    final now = DateTime.utc(2026, 12, 27, 12, 0, 0);
    final ctrl = OfferExpiryController(
      data: {'offerTtlSeconds': 18},
      now: () => now,
      onAccept: () {},
      onReject: () {},
    );
    expect(ctrl.remainingSeconds, 18);
    expect(ctrl.isPreExpired, isFalse);
    ctrl.dispose();

    final expiredCtrl = OfferExpiryController(
      data: {'remainingSeconds': 0},
      now: () => now,
      onAccept: () {},
      onReject: () {},
    );
    expect(expiredCtrl.isPreExpired, isTrue);
    expiredCtrl.dispose();
  });

  test('MissionRepository preserves serverNow and TTL keys on GoWash/GoEat offers',
      () async {
    final storage = _MemStorage()..values[AppStorage.keyAccessToken] = 'tok';
    final mock = MockClient((req) async {
      if (req.url.path.contains('/gowash/driver/bookings/active')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'gw-1',
                'status': 'pending',
                'price': 90,
                'offerExpiresAt': '2026-12-27T12:00:30Z',
                'serverNow': '2026-12-27T12:00:00Z',
                'offerTtlSeconds': 30,
              }
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id': 'ge-1',
              'restaurant_name': 'Snack Casa',
              'delivery_address': 'Maarif',
              'total_price': 60,
              'offerExpiresAt': '2026-12-27T12:01:00Z',
              'serverNow': '2026-12-27T12:00:10Z',
            }
          ],
        }),
        200,
      );
    });

    final repo = MissionRepository(
      apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
    );
    final gw = await repo.fetchActiveGoWashMissions();
    final ge = await repo.fetchPendingGoEatOffers();

    expect(gw.pendingOffers.first['serverNow'], '2026-12-27T12:00:00Z');
    expect(gw.pendingOffers.first['offerTtlSeconds'], 30);
    expect(ge.first['offerExpiresAt'], '2026-12-27T12:01:00Z');
    expect(ge.first['serverNow'], '2026-12-27T12:00:10Z');
  });

  test('DriverStore.syncServiceMissions prunes stale active only for target service',
      () {
    Mission mk(String id, ServiceType svc, MissionStatus st) => Mission(
          id: id,
          service: svc,
          clientName: 'C',
          clientPhone: '06',
          pickupAddress: 'P',
          destinationAddress: 'D',
          scheduledTime: DateTime.utc(2026, 12, 27),
          price: 40,
          distance: 1,
          estimatedMinutes: 5,
          status: st,
          currentStep: DeliveryStep.accepted,
        );

    DriverStore.instance.addMission(mk('gw-old', ServiceType.goWash, MissionStatus.active));
    DriverStore.instance.addMission(mk('gw-done', ServiceType.goWash, MissionStatus.completed));
    DriverStore.instance.addMission(mk('ge-keep', ServiceType.goEat, MissionStatus.active));

    DriverStore.instance.syncServiceMissions(
      ServiceType.goWash,
      [mk('gw-new', ServiceType.goWash, MissionStatus.active)],
    );

    final ids = DriverStore.instance.missions.map((m) => m.id).toSet();
    expect(ids, {'gw-new', 'gw-done', 'ge-keep'});
  });

  test('MissionOfferCoordinator tracks accepted IDs and dismisses active offer',
      () {
    var dismissed = 0;
    final coord = MissionOfferCoordinator.instance;
    coord.markGoWashAccepted('gw-1');
    expect(coord.isGoWashAccepted('gw-1'), isTrue);
    expect(coord.isGoWashShown('gw-1'), isTrue);

    coord.registerActiveOffer(
      service: 'goeat',
      id: 'ge-9',
      onDismiss: () => dismissed++,
    );
    expect(coord.isOfferActive('goeat', 'ge-9'), isTrue);
    coord.dismissActiveOffer();
    expect(dismissed, 1);
    expect(coord.hasActiveOffer, isFalse);
  });
}
