import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/history_models.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/domain/wallet_models.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/history_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/state/history_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemStorage extends TokenStorage {
  final Map<String, String> data = {};
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

String _makeJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.sig';
}

void main() {
  tearDown(() => DriverStore.instance.clear());

  group('JwtDecoder', () {
    test('parses valid claims and checks expiry', () {
      final exp = DateTime.utc(2026, 12, 26, 12, 0);
      final token = _makeJwt({
        'sub': 'drv-1',
        'role': 'driver',
        'phone': '+212600000001',
        'name': 'Karim',
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      });
      final claims = JwtDecoder.parseClaims(token);
      expect(claims, isNotNull);
      expect(claims!.subject, 'drv-1');
      expect(claims.role, 'driver');
      expect(claims.phone, '+212600000001');
      expect(claims.name, 'Karim');
      expect(claims.isExpiredAt(exp.subtract(const Duration(seconds: 1))), isFalse);
      expect(claims.isExpiredAt(exp), isTrue);
    });

    test('returns null for malformed tokens', () {
      expect(JwtDecoder.parseClaims('not-a-jwt'), isNull);
      expect(JwtDecoder.parseClaims('a.b'), isNull);
      expect(JwtDecoder.parseClaims('a.!!!.c'), isNull);
    });
  });

  group('Mission.copyWith & DriverStore', () {
    test('updateMissionStatus and completeTop preserve all 12 extended fields',
        () {
      final prepAt = DateTime.utc(2026, 12, 26, 10, 0);
      final acceptedAt = DateTime.utc(2026, 12, 26, 10, 1);
      final enRouteAt = DateTime.utc(2026, 12, 26, 10, 5);
      final msg = ChatMessage(
        id: 'm1',
        text: 'Bonjour',
        isFromDriver: true,
        timestamp: acceptedAt,
      );
      final original = Mission(
        id: 'ord-42',
        service: ServiceType.goEat,
        clientName: 'Salma',
        clientPhone: '+212611111111',
        pickupAddress: 'Resto A',
        destinationAddress: 'Maarif',
        scheduledTime: prepAt,
        price: 15,
        distance: 3.2,
        estimatedMinutes: 18,
        chatMessages: [msg],
        acceptedAt: acceptedAt,
        enRouteAt: enRouteAt,
        clientLat: 33.58,
        clientLng: -7.63,
        pickupLat: 33.57,
        pickupLng: -7.61,
        deliveryLat: 33.59,
        deliveryLng: -7.64,
        estimatedPrepMinutes: 12,
        prepAcceptedAt: prepAt,
        orderStatus: 'delivering',
      );

      final store = DriverStore.instance;
      store.addMission(original);
      store.updateMissionStatus(
        'ord-42',
        MissionStatus.active,
        DeliveryStep.enRoute,
      );

      final afterUpdate = store.missions.single;
      expect(afterUpdate.pickupLat, 33.57);
      expect(afterUpdate.pickupLng, -7.61);
      expect(afterUpdate.deliveryLat, 33.59);
      expect(afterUpdate.deliveryLng, -7.64);
      expect(afterUpdate.clientLat, 33.58);
      expect(afterUpdate.clientLng, -7.63);
      expect(afterUpdate.orderStatus, 'delivering');
      expect(afterUpdate.estimatedPrepMinutes, 12);
      expect(afterUpdate.prepAcceptedAt, prepAt);
      expect(afterUpdate.chatMessages.length, 1);
      expect(afterUpdate.acceptedAt, acceptedAt);
      expect(afterUpdate.enRouteAt, enRouteAt);

      store.completeTop();
      final afterComplete = store.missions.single;
      expect(afterComplete.status, MissionStatus.completed);
      expect(afterComplete.deliveryLat, 33.59);
      expect(afterComplete.orderStatus, 'delivering');
      expect(store.totalEarnings, 15);
    });

    test('applyConfirmedOnline notifies listeners and clear resets everything', () {
      final store = DriverStore.instance;
      var notified = 0;
      store.addListener(() => notified++);

      store.setDriverInfo(id: 'd1', name: 'Ali', phone: '+212600000000');
      store.applyConfirmedOnline(true);
      expect(store.isOnline, isTrue);
      expect(notified, 2);

      store.clear();
      expect(store.driverId, isNull);
      expect(store.driverName, isNull);
      expect(store.isOnline, isFalse);
      expect(store.missions, isEmpty);
      expect(store.totalEarnings, 0);
    });
  });

  group('WalletTransaction', () {
    test('maps earning/credit/payout/debit accurately', () {
      expect(
        WalletTransaction.fromJson({'tx_type': 'earning', 'amount_dh': '10'})
            .kind,
        WalletTxKind.credit,
      );
      expect(
        WalletTransaction.fromJson({'tx_type': 'credit', 'amount_dh': 15}).kind,
        WalletTxKind.credit,
      );
      expect(
        WalletTransaction.fromJson({'tx_type': 'payout', 'amount_dh': 50}).kind,
        WalletTxKind.payout,
      );
      expect(
        WalletTransaction.fromJson({'tx_type': 'reset', 'amount_dh': -20}).kind,
        WalletTxKind.debit,
      );
    });
  });

  group('HistoryController', () {
    test('sorts newest-first and preserves totals when one service fails',
        () async {
      final storage = _MemStorage()..data[AppStorage.keyAccessToken] = 'tok';
      final mock = MockClient((req) async {
        if (req.url.path.contains('/goeat/')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'old',
                  'status': 'delivered',
                  'delivery_fee': 10,
                  'total_price': 100,
                  'delivery_address': 'A',
                  'restaurant_name': 'R1',
                  'created_at': '2026-12-20T10:00:00Z',
                },
                {
                  'id': 'new',
                  'status': 'delivered',
                  'delivery_fee': 12,
                  'total_price': 120,
                  'delivery_address': 'B',
                  'restaurant_name': 'R2',
                  'created_at': '2026-12-25T10:00:00Z',
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path.contains('/gowash/')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'w1',
                  'status': 'completed',
                  'price': 80,
                  'vehicle_type': 'SUV',
                  'pack_name': 'Gold',
                  'selected_date': '2026-12-26',
                  'selected_time': '09:00',
                  'created_at': '2026-12-26T09:00:00Z',
                },
              ],
            }),
            200,
          );
        }
        // GoRide fails with 500
        return http.Response('{}', 500);
      });

      final api = DriverApiClient(httpClient: mock, tokenStorage: storage);
      final ctrl = HistoryController(
        repository: HistoryRepository(apiClient: api),
      );
      await ctrl.load();

      expect(ctrl.error, isNull);
      expect(ctrl.isUnavailable(0), isFalse);
      expect(ctrl.isUnavailable(1), isFalse);
      expect(ctrl.isUnavailable(2), isTrue);
      expect(ctrl.snapshot.goEat.items.map((e) => e.id).toList(), ['new', 'old']);
      expect(ctrl.totalCount, 3);
      expect(ctrl.totalEarned, 102);
      expect(mapHistoryStatus('washing').label, 'En lavage');
      expect(mapHistoryStatus('completed').label, 'Terminé ✓');
    });
  });
}
