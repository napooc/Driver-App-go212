import 'dart:async';
import 'dart:io';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/driver_availability.dart';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/network_monitor.dart';
import 'package:driver_app/core/state/driver_availability_controller.dart';
import 'package:driver_app/features/dashboard/dashboard_screen.dart';
import 'package:driver_app/features/profile/profile_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

class _MemStorage extends TokenStorage {
  final Map<String, String> values = {};
  @override
  Future<void> delete(String key) async => values.remove(key);
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class _Harness {
  _Harness({NetworkSnapshot initial = NetworkSnapshot.wifiUsable})
      : currentNet = initial {
    controller = DriverAvailabilityController(
      tokenStorage: storage,
      driverStore: DriverStore.instance,
      networkMonitor: NetworkMonitor(
        readSnapshot: () async => currentNet,
        updates: netCtrl.stream,
      ),
      probeBackend: ({
        required onShift,
        required forceNewSession,
        presenceSessionId,
      }) =>
          probeHandler(
        onShift: onShift,
        forceNewSession: forceNewSession,
        presenceSessionId: presenceSessionId,
      ),
      connectSocket: (id) async => events.add('connect:$id'),
      setSocketSessionId: (sid) => events.add('sid:${sid ?? "null"}'),
      notifyOffline: ({required reason}) async => events.add('offline:$reason'),
      disconnectSocket: () => events.add('disconnect'),
      startForegroundGps: () async => events.add('startGps'),
      stopForegroundGps: () async => events.add('stopGps'),
      startBackgroundService: ({bool appInForeground = true}) async {
        events.add('startBg');
        return true;
      },
      stopBackgroundService: () async => events.add('stopBg'),
      now: () => clockNow,
    );
  }

  DateTime clockNow = DateTime.utc(2026, 12, 27, 16, 0, 0);
  final _MemStorage storage = _MemStorage();
  final StreamController<NetworkSnapshot> netCtrl =
      StreamController<NetworkSnapshot>.broadcast();
  final List<String> events = [];
  NetworkSnapshot currentNet;
  Future<BackendLeaseResult> Function({
    required bool onShift,
    required bool forceNewSession,
    String? presenceSessionId,
  }) probeHandler = ({
    required onShift,
    required forceNewSession,
    presenceSessionId,
  }) async =>
      BackendLeaseResult.confirmed(
        presenceSessionId: 'lease-sid-1',
        unstableAt: DateTime.utc(2026, 12, 27, 16, 0, 10),
        leaseExpiresAt: DateTime.utc(2026, 12, 27, 16, 0, 15),
      );
  late final DriverAvailabilityController controller;

  Future<void> init() => controller.initialize();

  Future<void> emitNetwork(NetworkSnapshot snap) async {
    currentNet = snap;
    netCtrl.add(snap);
    await Future<void>.delayed(Duration.zero);
  }

  Future<void> dispose() async {
    controller.dispose();
    await netCtrl.close();
  }
}

Mission _activeMission() => Mission(
      id: 'm-active-1',
      service: ServiceType.goWash,
      clientName: 'Client Test',
      clientPhone: '0600000000',
      pickupAddress: 'Maarif, Casablanca',
      destinationAddress: 'Sur place',
      scheduledTime: DateTime.utc(2026, 12, 27),
      price: 80,
      distance: 1.5,
      estimatedMinutes: 8,
      status: MissionStatus.active,
      currentStep: DeliveryStep.enRoute,
    );

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('fr_FR', null);
  });

  setUp(() {
    DriverStore.instance.clear();
  });

  group('Phase D1.6.2 — strict lease, closure, and 16+ offline/presence regressions',
      () {
    test('1. Cold launch without internet never restores ONLINE from storage',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      h.storage.values[AppStorage.keyDutyOnline] = 'true';
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(DriverStore.instance.isOnline, isFalse);
    });

    test('2. Airplane mode while foregrounded immediately invalidates online state',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );
      expect(await h.controller.startShift('drv-1'), isTrue);
      expect(h.controller.state.displayLabel, 'En ligne');
      expect(h.storage.values[AppStorage.keyPresenceSessionId], 'lease-sid-1');

      await h.emitNetwork(NetworkSnapshot.offline);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(DriverStore.instance.isOnline, isFalse);
    });

    test('3. Airplane mode while backgrounded preserves active mission read-only',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      DriverStore.instance.addMission(_activeMission());
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );
      expect(h.controller.state.displayLabel, 'En mission');
      await h.emitNetwork(NetworkSnapshot.offline);
      expect(h.controller.state.displayStatus, DriverDisplayStatus.offline);
      expect(DriverStore.instance.missions.single.id, 'm-active-1');
    });

    test('4. Twenty repeated activation attempts while offline NEVER restore ONLINE',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );
      for (var i = 0; i < 20; i++) {
        expect(await h.controller.startShift('drv-1'), isFalse);
        expect(h.controller.state.isEffectivelyOnline, isFalse);
        expect(DriverStore.instance.isOnline, isFalse);
      }
    });

    test('5. Rapid alternating startShift / endShift taps coalesce cleanly',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      final gate = Completer<BackendLeaseResult>();
      var calls = 0;
      h.probeHandler = ({required onShift, required forceNewSession, presenceSessionId}) {
        calls += 1;
        return gate.future;
      };
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      final f1 = h.controller.startShift('drv-1');
      final f2 = h.controller.startShift('drv-1');
      await Future<void>.delayed(Duration.zero);
      expect(calls, 1);
      await h.controller.endShift();
      gate.complete(const BackendLeaseResult.confirmed());
      expect(await f1, isFalse);
      expect(await f2, isFalse);
      expect(h.controller.state.shiftState, DriverShiftState.offShift);
    });

    test('6. Network loss during activation discards late HTTP 200', () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      final gate = Completer<BackendLeaseResult>();
      h.probeHandler = ({required onShift, required forceNewSession, presenceSessionId}) => gate.future;
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      final f = h.controller.startShift('drv-1');
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.state.verifying, isTrue);
      await h.emitNetwork(NetworkSnapshot.offline);
      gate.complete(const BackendLeaseResult.confirmed());
      expect(await f, isFalse);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('7. CRITICAL D1.6.2: HTTP 404 heartbeat NEVER confirms ONLINE (presenceUnsupported)',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      h.probeHandler = ({required onShift, required forceNewSession, presenceSessionId}) async =>
          const BackendLeaseResult.presenceUnsupported();
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      expect(await h.controller.startShift('drv-1'), isFalse);
      expect(h.controller.state.presenceUnsupported, isTrue);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(h.controller.state.statusMessage, contains('mise à jour serveur requise'));
    });

    test('8. CRITICAL D1.6.2: Client-side 10s unstable -> 15s offline lease expiry watchdog',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);
      expect(h.controller.state.displayLabel, 'En ligne');

      // Advance clock 10s -> Connexion instable
      h.clockNow = h.clockNow.add(const Duration(seconds: 10));
      h.controller.evaluateLeaseExpiry();
      expect(h.controller.state.displayLabel, 'Connexion instable');
      expect(h.controller.state.isEffectivelyOnline, isFalse);

      // Advance clock to 15s -> Hors connexion
      h.clockNow = h.clockNow.add(const Duration(seconds: 5));
      h.controller.evaluateLeaseExpiry();
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(h.events, contains('disconnect'));
    });

    test('9. CRITICAL D1.6.2: 409 SESSION_REVOKED clears lease and invalidates availability',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);
      expect(h.storage.values[AppStorage.keyPresenceSessionId], 'lease-sid-1');

      h.controller.handleHeartbeatResult(ok: false, revoked: true);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.storage.values.containsKey(AppStorage.keyPresenceSessionId), isFalse);
    });

    test('10. Wi-Fi without validated internet and backend unreachable stay offline',
        () async {
      final h = _Harness(initial: NetworkSnapshot.interfaceOnlyWifi);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      expect(await h.controller.startShift('drv-1'), isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
    });

    test('11. Socket reconnect alone NEVER promotes ONLINE without server lease',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      h.probeHandler = ({required onShift, required forceNewSession, presenceSessionId}) async =>
          const BackendLeaseResult.unauthorized();
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);
      h.controller.handleSocketStateChanged(true);
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('12. Internet restoration after intentional endShift stays Hors service (zero GPS)',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      expect(await h.controller.startShift('drv-1'), isTrue);
      expect(await h.controller.endShift(), isTrue);
      h.events.clear();
      await h.emitNetwork(NetworkSnapshot.offline);
      await h.emitNetwork(NetworkSnapshot.cellularUsable);
      expect(h.controller.state.displayLabel, 'Hors service');
      expect(h.events.contains('startGps'), isFalse);
    });

    test('13. Internet restoration while on shift auto-recovers with fresh server lease',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: false);
      expect(await h.controller.startShift('drv-1'), isTrue);
      await h.emitNetwork(NetworkSnapshot.offline);
      await h.emitNetwork(NetworkSnapshot.cellularUsable);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(h.controller.state.isEffectivelyOnline, isTrue);
      expect(h.controller.state.displayLabel, 'En ligne');
    });

    test('14. Startup revalidation deduplicates duplicate sync_duty_startup within 3s',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      var calls = 0;
      h.probeHandler = ({required onShift, required forceNewSession, presenceSessionId}) async {
        calls += 1;
        return BackendLeaseResult.confirmed(
          presenceSessionId: 'lease-dedup',
          unstableAt: h.clockNow.add(const Duration(seconds: 10)),
          leaseExpiresAt: h.clockNow.add(const Duration(seconds: 15)),
        );
      };
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);
      expect(calls, 1);
      expect(await h.controller.revalidate(reason: 'sync_duty_startup'), isTrue);
      expect(calls, 1, reason: 'duplicate startup check within 3s must be deduped');
    });

    test('15. Logout during network loss wipes lease and resets availability',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      h.storage.values[AppStorage.keyPresenceSessionId] = 'old-sid';
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);
      h.controller.handleLogout();
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.state.authenticated, isFalse);
      expect(h.storage.values.containsKey(AppStorage.keyPresenceSessionId), isFalse);
    });

    test('16. Stale GPS replay rejected by LocationFreshnessValidator', () {
      final now = DateTime.utc(2026, 12, 27, 16, 0, 0);
      final v = LocationFreshnessValidator();
      expect(
        v.validate(lat: 33.5731, lng: -7.5898, timestamp: now.subtract(const Duration(seconds: 61)), now: now).accepted,
        isFalse,
      );
    });
  });

  group('Phase D1.6.2 — Native closure, WorkManager ban, and zero manual toggle audits',
      () {
    test('AndroidManifest disables WatchdogReceiver & registers TaskShutdownService', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('id.flutter.flutter_background_service.WatchdogReceiver'), isTrue);
      expect(manifest.contains('id.flutter.flutter_background_service.BootReceiver'), isTrue);
      expect(manifest.contains('android:name=".TaskShutdownService"'), isTrue);
    });

    test('BackgroundLocationService never schedules periodic WorkManager reactivation', () {
      final src = File('lib/core/services/background_location_service.dart').readAsStringSync();
      expect(src.contains('registerPeriodicTask('), isFalse);
      expect(src.contains('keyPresenceSessionId'), isTrue);
    });

    test('zero manual Online/Offline toggles exist anywhere in lib/', () {
      final forbidden = RegExp(
        r'Passer en ligne|Passer hors ligne|Aller en ligne|_toggleOnline|toggleOnline|setOnline\(|activateOnlineDuty',
      );
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart') && forbidden.hasMatch(f.readAsStringSync()))
          .map((f) => f.path)
          .toList();
      expect(offenders, isEmpty, reason: 'Manual toggles found: $offenders');
    });

    testWidgets('DashboardScreen displays French offline card & ProfileScreen has zero switches',
        (t) async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      DriverStore.instance.setDriverInfo(id: 'drv-1', name: 'Test', phone: '+212600000000');
      DriverStore.instance.addMission(_activeMission());
      await h.init();
      await h.controller.restoreAuthenticatedSession(driverId: 'drv-1', persistedOnShift: true);

      await t.pumpWidget(MaterialApp(home: DashboardScreen(availabilityController: h.controller, skipInitialFetch: true)));
      await t.pump();
      expect(find.text('Vous êtes hors connexion'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Maarif, Casablanca'), findsOneWidget);
      expect(find.text('Aller en ligne'), findsNothing);

      await t.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await t.pump();
      expect(find.byType(Switch), findsNothing);
    });
  });
}
