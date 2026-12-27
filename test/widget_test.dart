import 'dart:convert';
import 'package:driver_app/core/domain/driver_session.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/auth_repository.dart';
import 'package:driver_app/core/repositories/history_repository.dart';
import 'package:driver_app/core/repositories/wallet_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/state/history_controller.dart';
import 'package:driver_app/core/state/wallet_controller.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/features/splash/splash_screen.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';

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
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('fr_FR', null);
    await initializeDateFormatting('fr', null);
  });

  testWidgets('SplashScreen mounts and disposes cleanly with zero pending timers',
      (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          splashDelay: const Duration(milliseconds: 500),
          restoreSessionOverride: () async =>
              SessionRestoreOutcome.unauthenticated,
        ),
      ),
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('LoginScreen validates empty fields and never stores saved_password',
      (t) async {
    final storage = _MemStorage();
    final mock = MockClient((req) async => http.Response(
          jsonEncode({
            'data': {
              'access_token': 'tok',
              'refresh_token': 'ref',
              'user': {'id': 'u1', 'name': 'Test', 'phone': '+212600000000'},
            },
          }),
          200,
        ));
    final repo = AuthRepository(
      apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
      tokenStorage: storage,
      disconnectSocket: () {},
      clearGeocodingCache: () {},
      onSessionRestored: ({required driverId, required persistedOnShift}) async {},
      onAvailabilityLogout: () {},
    );

    await t.pumpWidget(MaterialApp(home: LoginScreen(authRepository: repo)));
    await t.pump(const Duration(milliseconds: 1000));

    // Empty validation errors
    final submitBtn = find.text('Se connecter');
    await t.ensureVisible(submitBtn);
    await t.pump();
    await t.tap(submitBtn);
    await t.pump();
    expect(find.text('Téléphone requis'), findsOneWidget);
    expect(find.text('Mot de passe requis'), findsOneWidget);

    // Direct repository check confirms saved_password is never persisted
    final res = await repo.login(
      phone: '+212600000000',
      password: 'secret-value',
      rememberPhone: true,
    );
    expect(res.success, isTrue);
    expect(storage.values[AppStorage.keySavedPhone], '+212600000000');
    expect(storage.values.containsKey(AppStorage.keySavedPass), isFalse);
  });

  testWidgets('WalletScreen renders root tab without back button and masks tx amounts',
      (t) async {
    final storage = _MemStorage()..values[AppStorage.keyAccessToken] = 'tok';
    final mock = MockClient((req) async => http.Response(
          jsonEncode({
            'data': {
              'balance_dh': 125.5,
              'total_earned': 200,
              'total_paid': 74.5,
              'transactions': [
                {
                  'tx_type': 'earning',
                  'amount_dh': 15,
                  'description': 'Livraison #1',
                  'created_at': '2026-12-26T10:00:00Z',
                },
                {
                  'tx_type': 'payout',
                  'amount_dh': 50,
                  'description': 'Virement admin',
                  'created_at': '2026-12-25T10:00:00Z',
                },
              ],
            },
          }),
          200,
        ));
    final ctrl = WalletController(
      repository: WalletRepository(
        apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
      ),
    );
    addTearDown(ctrl.dispose);

    await t.pumpWidget(MaterialApp(home: WalletScreen(controller: ctrl)));
    await t.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.text('125.50 DH'), findsOneWidget);
    expect(find.text('+15.00 DH'), findsOneWidget);
    expect(find.text('Paiement'), findsOneWidget);

    await t.tap(find.byTooltip('Masquer le solde'));
    await t.pump();
    expect(find.text('•••••• DH'), findsOneWidget);
    expect(find.text('•••• DH'), findsNWidgets(2));
  });

  testWidgets('HistoryScreen renders root tab safely and preserves totals on partial error',
      (t) async {
    final storage = _MemStorage()..values[AppStorage.keyAccessToken] = 'tok';
    final mock = MockClient((req) async {
      if (req.url.path.contains('/goeat/')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'g1',
                'status': 'delivered',
                'delivery_fee': 12,
                'total_price': 90,
                'delivery_address': 'Maarif',
                'restaurant_name': 'Snack Atlas',
                'created_at': '2026-12-26T11:00:00Z',
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path.contains('/gowash/')) {
        return http.Response(jsonEncode({'data': []}), 200);
      }
      return http.Response('{}', 500);
    });
    final ctrl = HistoryController(
      repository: HistoryRepository(
        apiClient: DriverApiClient(httpClient: mock, tokenStorage: storage),
      ),
    );
    addTearDown(ctrl.dispose);

    await t.pumpWidget(MaterialApp(home: HistoryScreen(controller: ctrl)));
    await t.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.text('12 DH'), findsOneWidget);
    expect(find.text('Snack Atlas'), findsOneWidget);
  });
}
