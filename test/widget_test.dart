import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:driver_app/core/widgets/map_widget.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:driver_app/main.dart';
import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:driver_app/features/splash/splash_screen.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/profile/profile_screen.dart';
import 'package:driver_app/features/missions/missions_screen.dart';
import 'package:driver_app/features/profile/help_support_screen.dart';
import 'package:driver_app/features/profile/settings_screen.dart';
import 'package:driver_app/features/profile/documents_screen.dart';

void main() {
  testWidgets('Delivery timeline adapts to large text', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: SizedBox(
                    width: 288,
                    child: MissionTimeline(
                        steps: ['Retrait', 'Collecte', 'En route', 'Client', 'Livrée'],
                        current: 2))))));
    expect(find.text('En route'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNWidgets(2));
  });
  testWidgets('App smoke test', (tester) async {
    await tester.pumpWidget(const Go212DriverApp());
    expect(find.byType(SplashScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });
  test('Map waits for GPS without claiming a position', () {
    const map = MapWidget();
    expect(map.driverPosition, isNull);
    expect(map.routePoints, isEmpty);
    expect(map.destination, isNull);
    const fix = LatLng(34, -6);
    const destination = LatLng(35, -5);
    expect(const MapWidget(driverPosition: fix, destination: destination).initialCenter, fix);
    expect(const MapWidget(destination: destination).initialCenter, destination);
  });
  testWidgets('Four visible destinations at compact width', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int index = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            bottomNavigationBar:
                DriverNavigation(index: index, onSelect: (value) => index = value))));
    for (final entry in ['Carte', 'Historique', 'Portefeuille', 'Profil'].asMap().entries) {
      await tester.tap(find.text(entry.value));
      await tester.pump();
      expect(index, entry.key);
    }
  });
  test('DH formatting', () {
    expect(dh(0), '0,00 DH');
    expect(dh(1.5), '1,50 DH');
  });
  testWidgets('Login validates required fields before submitting', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('Se connecter'));
    await tester.tap(find.text('Se connecter'));
    await tester.pump();
    expect(find.text('Téléphone requis'), findsOneWidget);
    expect(find.text('Mot de passe requis'), findsOneWidget);
  });
  testWidgets('Mission actions work at narrow width and larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int accepted = 0, rejected = 0;
    for (final food in [true, false]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MediaQuery(
                  data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
                  child: MissionOffer(
                      data: const {},
                      food: food,
                      remaining: 30,
                      accept: () => accepted++,
                      reject: () => rejected++)))));
      for (final label in ['Accepter', 'Refuser']) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pump();
      }
    }
    expect(accepted, 2);
    expect(rejected, 2);
  });
  for (final page in const <Widget>[
    WalletScreen(),
    HistoryScreen(),
    ProfileScreen(available: false),
    MissionsScreen(),
    HelpSupportScreen(),
    SettingsScreen(),
    DocumentsScreen()
  ]) {
    testWidgets('Compact ${page.runtimeType}', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  }
}
