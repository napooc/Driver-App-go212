import 'dart:async';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Single authoritative foreground GPS tracker for the GO212 Driver App.
///
/// Guarantees:
/// - At most ONE active [StreamSubscription<Position>] exists across the app.
/// - Zero backend location emission when off-duty or logged out.
/// - UI-free (`ChangeNotifier` only — no `material.dart` or `BuildContext`).
class DriverLocationTracker extends ChangeNotifier {
  DriverLocationTracker({
    Future<bool> Function()? isLocationServiceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<Position> Function({
      required LocationAccuracy desiredAccuracy,
      Duration? timeLimit,
    })? getCurrentPosition,
    Future<Position?> Function()? getLastKnownPosition,
    Stream<Position> Function(LocationSettings)? positionStreamFactory,
    this._minEmitInterval = const Duration(seconds: 5),
    DateTime Function()? now,
  })  : _isLocationServiceEnabled =
            isLocationServiceEnabled ?? Geolocator.isLocationServiceEnabled,
        _checkPermission = checkPermission ?? Geolocator.checkPermission,
        _requestPermission = requestPermission ?? Geolocator.requestPermission,
        _getCurrentPosition = getCurrentPosition ?? _defaultGetCurrentPosition,
        _getLastKnownPosition =
            getLastKnownPosition ?? Geolocator.getLastKnownPosition,
        _positionStreamFactory =
            positionStreamFactory ?? _defaultPositionStream,
        _now = now ?? DateTime.now;

  static final DriverLocationTracker instance = DriverLocationTracker();

  static Future<Position> _defaultGetCurrentPosition({
    required LocationAccuracy desiredAccuracy,
    Duration? timeLimit,
  }) =>
      Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: desiredAccuracy,
          timeLimit: timeLimit,
        ),
      );

  static Stream<Position> _defaultPositionStream(LocationSettings settings) =>
      Geolocator.getPositionStream(locationSettings: settings);

  final Future<bool> Function() _isLocationServiceEnabled;
  final Future<LocationPermission> Function() _checkPermission;
  final Future<LocationPermission> Function() _requestPermission;
  final Future<Position> Function({
    required LocationAccuracy desiredAccuracy,
    Duration? timeLimit,
  }) _getCurrentPosition;
  final Future<Position?> Function() _getLastKnownPosition;
  final Stream<Position> Function(LocationSettings) _positionStreamFactory;
  final Duration _minEmitInterval;
  final DateTime Function() _now;
  final LocationFreshnessValidator _validator = LocationFreshnessValidator();

  void Function({
    required double lat,
    required double lng,
    required double heading,
    required double speed,
    required DateTime timestamp,
  })? onDriverLocation;

  void Function({
    required String missionId,
    required double lat,
    required double lng,
    required double heading,
  })? onMissionLocation;

  /// Fired whenever GPS availability changes independently of network presence.
  void Function(DriverGpsAvailability availability)? onGpsAvailabilityChanged;

  StreamSubscription<Position>? _positionSub;
  Position? _currentPosition;
  String? _lastError;
  String? _activeMissionId;
  DateTime? _lastEmitAt;
  DriverGpsAvailability _gpsAvailability = DriverGpsAvailability.unavailable;
  bool _dutyActive = false;
  bool _starting = false;

  Position? get currentPosition => _currentPosition;
  String? get lastError => _lastError;
  String? get activeMissionId => _activeMissionId;
  DriverGpsAvailability get gpsAvailability => _gpsAvailability;
  bool get isTracking => _positionSub != null && _dutyActive;

  void _setGpsAvailability(DriverGpsAvailability next) {
    if (_gpsAvailability == next) return;
    _gpsAvailability = next;
    onGpsAvailabilityChanged?.call(next);
  }

  Future<bool> _ensureReady({required bool promptPermission}) async {
    final serviceEnabled = await _isLocationServiceEnabled();
    if (!serviceEnabled) {
      _lastError = 'Activez la localisation sur votre téléphone.';
      _setGpsAvailability(DriverGpsAvailability.disabled);
      notifyListeners();
      return false;
    }

    var perm = await _checkPermission();
    if (perm == LocationPermission.denied && promptPermission) {
      perm = await _requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      _lastError = 'Autorisez la localisation pour utiliser la carte.';
      _setGpsAvailability(DriverGpsAvailability.permissionDenied);
      notifyListeners();
      return false;
    }

    if (_lastError != null) {
      _lastError = null;
      notifyListeners();
    }
    return true;
  }

  /// Starts the single foreground GPS stream while on duty.
  ///
  /// Repeated calls are safe no-ops unless [forceInitialFix] is true.
  Future<void> startForegroundTracking({bool forceInitialFix = false}) async {
    _dutyActive = true;
    if (_starting) return;
    if (_positionSub != null) {
      if (forceInitialFix) {
        await _acquireInitialFix(promptPermission: false);
      }
      return;
    }

    _starting = true;
    try {
      final ok = await _ensureReady(promptPermission: true);
      if (!ok || !_dutyActive) return;

      await _acquireInitialFix(promptPermission: false);
      if (!_dutyActive || _positionSub != null) return;

      _positionSub = _positionStreamFactory(
        const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(
        _handlePosition,
        onError: (_) {
          _positionSub = null;
          _lastError = 'Signal GPS interrompu.';
          _setGpsAvailability(DriverGpsAvailability.unavailable);
          notifyListeners();
        },
        onDone: () {
          _positionSub = null;
          notifyListeners();
        },
        cancelOnError: true,
      );
      notifyListeners();
    } finally {
      _starting = false;
    }
  }

  Future<void> _acquireInitialFix({required bool promptPermission}) async {
    try {
      final ok = await _ensureReady(promptPermission: promptPermission);
      if (!ok || !_dutyActive) return;

      final pos = await _getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      if (!_dutyActive) return;
      _handlePosition(pos);
    } catch (e) {
      if (kDebugMode) debugPrint('DriverLocationTracker initial fix unavailable');
      try {
        final last = await _getLastKnownPosition();
        if (last != null && _dutyActive) {
          // Local map centering only — never emit stale last-known fix as live GPS.
          _currentPosition = last;
          notifyListeners();
          final check = _validator.validate(
            lat: last.latitude,
            lng: last.longitude,
            timestamp: last.timestamp,
            now: _now(),
          );
          if (check.accepted) {
            _handlePosition(last, alreadyValidated: true);
            return;
          }
        }
      } catch (_) {}
      if (_dutyActive) {
        _lastError = 'Position GPS temporairement indisponible.';
        _setGpsAvailability(DriverGpsAvailability.unavailable);
        notifyListeners();
      }
    }
  }

  void _handlePosition(Position pos, {bool alreadyValidated = false}) {
    if (!_dutyActive) return;
    if (!alreadyValidated) {
      final check = _validator.validate(
        lat: pos.latitude,
        lng: pos.longitude,
        timestamp: pos.timestamp,
        now: _now(),
      );
      if (!check.accepted) {
        // Stale or out-of-order fix: never emit as current live GPS.
        if (check.reason == 'stale_timestamp') {
          _setGpsAvailability(DriverGpsAvailability.unavailable);
        }
        return;
      }
    }

    _currentPosition = pos;
    _lastError = null;
    _setGpsAvailability(DriverGpsAvailability.available);
    notifyListeners();

    final now = _now();
    if (_lastEmitAt == null || now.difference(_lastEmitAt!) >= _minEmitInterval) {
      _lastEmitAt = now;
      onDriverLocation?.call(
        lat: pos.latitude,
        lng: pos.longitude,
        heading: pos.heading,
        speed: pos.speed,
        timestamp: pos.timestamp.toUtc(),
      );
    }

    final missionId = _activeMissionId;
    if (missionId != null && missionId.isNotEmpty) {
      onMissionLocation?.call(
        missionId: missionId,
        lat: pos.latitude,
        lng: pos.longitude,
        heading: pos.heading,
      );
    }
  }

  /// Binds an active mission to receive position updates from the single stream.
  void setActiveMission(String missionId) {
    if (missionId.isEmpty) return;
    _activeMissionId = missionId;
    final pos = _currentPosition;
    if (pos != null && _dutyActive) {
      onMissionLocation?.call(
        missionId: missionId,
        lat: pos.latitude,
        lng: pos.longitude,
        heading: pos.heading,
      );
    }
  }

  /// Clears active mission forwarding without stopping dashboard duty tracking.
  void clearActiveMission([String? missionId]) {
    if (missionId == null || _activeMissionId == missionId) {
      _activeMissionId = null;
    }
  }

  /// Off-duty one-shot position lookup for centering the map ONLY.
  ///
  /// Never starts a stream and never emits location events to the backend.
  Future<Position?> fetchOneShotPositionForMap() async {
    final ok = await _ensureReady(promptPermission: true);
    if (!ok) return null;
    try {
      final pos = await _getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      _currentPosition = pos;
      _lastError = null;
      notifyListeners();
      return pos;
    } catch (_) {
      _lastError = 'Position GPS temporairement indisponible.';
      notifyListeners();
      return null;
    }
  }

  /// Stops foreground GPS tracking immediately.
  Future<void> stopTracking({bool clearPosition = false}) async {
    _dutyActive = false;
    final sub = _positionSub;
    _positionSub = null;
    _activeMissionId = null;
    _lastEmitAt = null;
    _validator.reset();
    await sub?.cancel();
    if (clearPosition) {
      _currentPosition = null;
      _lastError = null;
      _setGpsAvailability(DriverGpsAvailability.unavailable);
    }
    notifyListeners();
  }

  /// Full stop and state wipe for logout or account switch.
  Future<void> resetForLogout() => stopTracking(clearPosition: true);
}
