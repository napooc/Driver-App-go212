import 'dart:async';
import 'package:driver_app/core/services/driver_location_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

Position _pos(
  double lat,
  double lng, {
  double heading = 90,
  double speed = 5,
  DateTime? timestamp,
}) =>
    Position(
      latitude: lat,
      longitude: lng,
      timestamp: timestamp ?? DateTime.utc(2026, 12, 27, 1, 0, 0),
      accuracy: 4.0,
      altitude: 0.0,
      altitudeAccuracy: 1.0,
      heading: heading,
      headingAccuracy: 1.0,
      speed: speed,
      speedAccuracy: 0.5,
    );

void main() {
  test('repeated startForegroundTracking calls create exactly ONE GPS stream',
      () async {
    var streamCreations = 0;
    final ctrl = StreamController<Position>.broadcast();
    final driverEmits = <Map<String, dynamic>>[];

    var clock = DateTime.utc(2026, 12, 27, 1, 0, 0);
    final tracker = DriverLocationTracker(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.always,
      requestPermission: () async => LocationPermission.always,
      getCurrentPosition: ({required desiredAccuracy, timeLimit}) async =>
          _pos(33.5731, -7.5898),
      positionStreamFactory: (_) {
        streamCreations++;
        return ctrl.stream;
      },
      now: () => clock,
      minEmitInterval: const Duration(seconds: 5),
    );

    tracker.onDriverLocation = ({
      required lat,
      required lng,
      required heading,
      required speed,
      required timestamp,
    }) {
      driverEmits.add({'lat': lat, 'lng': lng});
    };

    await tracker.startForegroundTracking();
    await tracker.startForegroundTracking();
    await tracker.startForegroundTracking(forceInitialFix: true);

    expect(streamCreations, 1);
    expect(tracker.isTracking, isTrue);
    expect(driverEmits.length, 1); // throttled inside 5s window

    // Advance clock past throttle window and push a newer stream update
    clock = clock.add(const Duration(seconds: 6));
    ctrl.add(_pos(33.5740, -7.5900, timestamp: clock));
    await Future<void>.delayed(Duration.zero);

    expect(driverEmits.length, 2);
    expect(driverEmits.last['lat'], 33.5740);

    await tracker.stopTracking();
    await ctrl.close();
  });

  test('stopTracking cancels stream and off-duty one-shot never emits',
      () async {
    var canceled = false;
    final ctrl = StreamController<Position>(onCancel: () {
      canceled = true;
    });
    var driverEmits = 0;
    var missionEmits = 0;

    final fixedNow = DateTime.utc(2026, 12, 27, 1, 0, 0);
    final tracker = DriverLocationTracker(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      requestPermission: () async => LocationPermission.whileInUse,
      getCurrentPosition: ({required desiredAccuracy, timeLimit}) async =>
          _pos(33.58, -7.60, timestamp: fixedNow),
      positionStreamFactory: (_) => ctrl.stream,
      now: () => fixedNow,
    );

    tracker.onDriverLocation = ({
      required lat,
      required lng,
      required heading,
      required speed,
      required timestamp,
    }) {
      driverEmits++;
    };
    tracker.onMissionLocation = ({
      required missionId,
      required lat,
      required lng,
      required heading,
    }) {
      missionEmits++;
    };

    await tracker.startForegroundTracking();
    expect(driverEmits, 1);

    await tracker.stopTracking();
    expect(canceled, isTrue);
    expect(tracker.isTracking, isFalse);

    final oneShot = await tracker.fetchOneShotPositionForMap();
    expect(oneShot?.latitude, 33.58);
    expect(driverEmits, 1); // NO emission while off duty
    expect(missionEmits, 0);

    await ctrl.close();
  });

  test('active mission receives updates until clearActiveMission / resetForLogout',
      () async {
    final ctrl = StreamController<Position>.broadcast();
    final missionEmits = <String>[];

    var clock = DateTime.utc(2026, 12, 27, 1, 0, 0);
    final tracker = DriverLocationTracker(
      isLocationServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.always,
      requestPermission: () async => LocationPermission.always,
      getCurrentPosition: ({required desiredAccuracy, timeLimit}) async =>
          _pos(33.57, -7.58, timestamp: clock),
      positionStreamFactory: (_) => ctrl.stream,
      now: () => clock,
    );
    tracker.onMissionLocation = ({
      required missionId,
      required lat,
      required lng,
      required heading,
    }) {
      missionEmits.add('$missionId:$lat');
    };

    await tracker.startForegroundTracking();
    tracker.setActiveMission('m-1');
    expect(missionEmits, ['m-1:33.57']);

    clock = clock.add(const Duration(seconds: 6));
    ctrl.add(_pos(33.571, -7.581, timestamp: clock));
    await Future<void>.delayed(Duration.zero);
    expect(missionEmits.length, 2);

    // Clearing another ID leaves m-1 active
    tracker.clearActiveMission('other');
    expect(tracker.activeMissionId, 'm-1');

    // Clearing matching ID stops forwarding
    tracker.clearActiveMission('m-1');
    clock = clock.add(const Duration(seconds: 6));
    ctrl.add(_pos(33.572, -7.582, timestamp: clock));
    await Future<void>.delayed(Duration.zero);
    expect(missionEmits.length, 2);

    // Logout resets stream, cached position, and mission ID
    tracker.setActiveMission('m-2');
    await tracker.resetForLogout();
    expect(tracker.isTracking, isFalse);
    expect(tracker.currentPosition, isNull);
    expect(tracker.activeMissionId, isNull);

    await ctrl.close();
  });
}
