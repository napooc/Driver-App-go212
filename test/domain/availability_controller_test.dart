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
      probeBackend: ({required onShift}) => probeHandler(onShift: onShift),
      connectSocket: (id) async => events.add('connect:$id'),
      notifyOffline: ({required reason}) async => events.add('offline:$reason'),
      disconnectSocket: () => events.add('disconnect'),
      startForegroundGps: () async => events.add('startGps'),
      stopForegroundGps: () async => events.add('stopGps'),
      startBackgroundService: ({bool appInForeground = true}) async {
        events.add('startBg');
        return true;
      },
      stopBackgroundService: () async => events.add('stopBg'),
    );
  }

  final _MemStorage storage = _MemStorage();
  final StreamController<NetworkSnapshot> netCtrl =
      StreamController<NetworkSnapshot>.broadcast();
  final List<String> events = [];
  NetworkSnapshot currentNet;
  Future<BackendProbeResult> Function({required bool onShift}) probeHandler =
      ({required onShift}) async => BackendProbeResult.confirmed;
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

  group('Phase D1.6.1 — 16 mandatory offline & automatic presence regressions',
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
      expect(h.controller.state.displayStatus, DriverDisplayStatus.offline);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(DriverStore.instance.isOnline, isFalse);
      expect(h.events.contains('connect:drv-1'), isFalse);
      expect(h.events.contains('startGps'), isFalse);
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
      h.events.clear();

      // Airplane mode -> immediate offline (does NOT wait 28s!)
      await h.emitNetwork(NetworkSnapshot.offline);

      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.isEligibleForMissions, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(DriverStore.instance.isOnline, isFalse);
      expect(h.events, containsAll(['disconnect', 'stopGps']));
    });

    test('3. Airplane mode while backgrounded invalidates state and preserves active mission',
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
      expect(h.controller.state.isEligibleForMissions, isFalse);
      // Active mission preserved safely for read-only display.
      expect(DriverStore.instance.missions.length, 1);
      expect(DriverStore.instance.missions.first.id, 'm-active-1');
    });

    test('4. Return to application without internet stays offline on revalidate',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );

      final ok = await h.controller.revalidate(reason: 'app_resumed');
      expect(ok, isFalse);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
    });

    test('5. Twenty repeated activation attempts while offline NEVER restore ONLINE',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );

      for (var i = 0; i < 20; i++) {
        final ok = await h.controller.startShift('drv-1');
        expect(ok, isFalse, reason: 'attempt #$i must fail offline');
        expect(h.controller.state.isEffectivelyOnline, isFalse);
        expect(DriverStore.instance.isOnline, isFalse);
        expect(h.storage.values[AppStorage.keyDutyOnline], isNot('true'));
      }
    });

    test('6. Rapid alternating startShift / endShift taps remain consistent (single-flight)',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      final gate = Completer<BackendProbeResult>();
      var probeCalls = 0;
      h.probeHandler = ({required onShift}) {
        probeCalls += 1;
        return gate.future;
      };
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );

      final f1 = h.controller.startShift('drv-1');
      final f2 = h.controller.startShift('drv-1');
      await Future<void>.delayed(Duration.zero);
      expect(probeCalls, 1, reason: 'concurrent startShift calls must coalesce');
      await h.controller.endShift();
      gate.complete(BackendProbeResult.confirmed);

      expect(await f1, isFalse);
      expect(await f2, isFalse);
      expect(h.controller.state.shiftState, DriverShiftState.offShift);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('7 & 8. Network loss during activation discards late successful response',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      final gate = Completer<BackendProbeResult>();
      h.probeHandler = ({required onShift}) => gate.future;
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );

      final activation = h.controller.startShift('drv-1');
      await Future<void>.delayed(Duration.zero);
      expect(h.controller.state.verifying, isTrue);
      expect(h.controller.state.displayLabel, 'Connexion en cours');

      // OS loses network before probe completes.
      await h.emitNetwork(NetworkSnapshot.offline);
      // Late HTTP 200 arrives from old connection!
      gate.complete(BackendProbeResult.confirmed);

      expect(await activation, isFalse);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(DriverStore.instance.isOnline, isFalse);
    });

    test('9. Wi-Fi connected WITHOUT validated internet is treated as offline',
        () async {
      final h = _Harness(initial: NetworkSnapshot.interfaceOnlyWifi);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );

      expect(await h.controller.startShift('drv-1'), isFalse);
      expect(h.controller.state.networkState, DriverNetworkState.interfaceOnly);
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('10. Backend unreachable despite usable internet stays offline',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      h.probeHandler = ({required onShift}) async =>
          BackendProbeResult.unreachable;
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );

      expect(await h.controller.startShift('drv-1'), isFalse);
      expect(h.controller.state.networkState, DriverNetworkState.usable);
      expect(
        h.controller.state.backendState,
        BackendReachabilityState.unreachable,
      );
      expect(h.controller.state.displayLabel, 'Hors connexion');
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('11. Socket reconnect alone NEVER promotes driver to ONLINE without server auth',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      h.probeHandler = ({required onShift}) async =>
          BackendProbeResult.unauthorized;
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );

      h.controller.handleSocketStateChanged(true);
      await Future<void>.delayed(Duration.zero);

      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(
        h.controller.state.backendState,
        BackendReachabilityState.unauthorized,
      );
      expect(DriverStore.instance.isOnline, isFalse);
    });

    test('12. Internet restoration after intentional endShift stays Hors service (zero GPS)',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );
      expect(await h.controller.startShift('drv-1'), isTrue);
      expect(await h.controller.endShift(), isTrue);
      h.events.clear();

      await h.emitNetwork(NetworkSnapshot.offline);
      await h.emitNetwork(NetworkSnapshot.cellularUsable);

      expect(h.controller.state.shiftState, DriverShiftState.offShift);
      expect(h.controller.state.displayLabel, 'Hors service');
      expect(h.controller.state.isEffectivelyOnline, isFalse);
      expect(h.events.contains('startGps'), isFalse);
      expect(h.events.contains('connect:drv-1'), isFalse);
    });

    test('13. Internet restoration while intentionally on shift auto-recovers after server confirm',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: false,
      );
      expect(await h.controller.startShift('drv-1'), isTrue);
      await h.emitNetwork(NetworkSnapshot.offline);
      expect(h.controller.state.displayLabel, 'Hors connexion');

      await h.emitNetwork(NetworkSnapshot.cellularUsable);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(h.controller.state.isEffectivelyOnline, isTrue);
      expect(h.controller.state.displayLabel, 'En ligne');
    });

    test('14. Logout during network loss resets availability & cancels pending checks',
        () async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );

      final beforeGen = h.controller.sessionGeneration;
      h.controller.handleLogout();

      expect(h.controller.sessionGeneration, greaterThan(beforeGen));
      expect(h.controller.state.authenticated, isFalse);
      expect(h.controller.state.shiftState, DriverShiftState.offShift);
      expect(h.controller.state.isEffectivelyOnline, isFalse);
    });

    test('15. Background service / GPS availability cannot falsely mark driver offline or online',
        () async {
      final h = _Harness(initial: NetworkSnapshot.wifiUsable);
      addTearDown(h.dispose);
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );
      h.controller.updateGpsAvailability(DriverGpsAvailability.disabled);

      expect(h.controller.state.displayLabel, 'En ligne');
      expect(h.controller.state.gpsWarningLabel, 'GPS désactivé');
      expect(h.controller.state.isEffectivelyOnline, isTrue);
    });

    test('16. Stale GPS replay rejected by LocationFreshnessValidator', () {
      final now = DateTime.utc(2026, 12, 27, 15, 0, 0);
      final v = LocationFreshnessValidator();
      expect(
        v.validate(
          lat: 33.5731,
          lng: -7.5898,
          timestamp: now.subtract(const Duration(seconds: 61)),
          now: now,
        ).accepted,
        isFalse,
      );
    });
  });

  group('Phase D1.6.1 — UI automatic presence & zero manual toggle audit', () {
    test('zero manual Online/Offline toggle labels or handlers exist in lib/', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      final forbidden = RegExp(
        r'Passer en ligne|Passer hors ligne|Aller en ligne|_toggleOnline|toggleOnline|setOnline\(|activateOnlineDuty',
      );
      final offenders = <String>[];
      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        if (forbidden.hasMatch(content)) {
          offenders.add(file.path);
        }
      }
      expect(offenders, isEmpty, reason: 'Manual toggles found: $offenders');
    });

    testWidgets('DashboardScreen displays French offline card, active mission access, and zero toggles',
        (t) async {
      final h = _Harness(initial: NetworkSnapshot.offline);
      addTearDown(h.dispose);
      DriverStore.instance.setDriverInfo(
        id: 'drv-1',
        name: 'Test Driver',
        phone: '+212600000000',
      );
      DriverStore.instance.addMission(_activeMission());
      await h.init();
      await h.controller.restoreAuthenticatedSession(
        driverId: 'drv-1',
        persistedOnShift: true,
      );

      await t.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            availabilityController: h.controller,
            skipInitialFetch: true,
          ),
        ),
      );
      await t.pump();

      expect(find.text('Vous êtes hors connexion'), findsOneWidget);
      expect(
        find.text(
          'Vérifiez votre connexion Internet pour recevoir de nouvelles missions.',
        ),
        findsOneWidget,
      );
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Maarif, Casablanca'), findsOneWidget); // active mission preserved
      expect(find.text('Aller en ligne'), findsNothing);
      expect(find.text('Passer en ligne'), findsNothing);
      expect(find.text('Passer hors ligne'), findsNothing);
    });

    testWidgets('ProfileScreen renders non-interactive real-time status badge',
        (t) async {
      DriverStore.instance.setDriverInfo(
        id: 'drv-1',
        name: 'Test Driver',
        phone: '+212600000000',
      );
      await t.pumpWidget(const MaterialApp(home: ProfileScreen()));
      await t.pump();
      expect(find.text('Passer en ligne'), findsNothing);
      expect(find.text('Aller en ligne'), findsNothing);
      expect(find.byType(Switch), findsNothing);
    });
  });
}
