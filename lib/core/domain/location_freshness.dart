/// Pure domain models and validation rules for real-time driver GPS integrity.
///
/// Strictly UI-free so it can be shared across foreground tracking,
/// background location FGS, Socket.IO emission, and unit tests.
enum DriverGpsAvailability {
  available('fresh'),
  disabled('disabled'),
  permissionDenied('permission_denied'),
  unavailable('unavailable');

  const DriverGpsAvailability(this.wireValue);

  /// Backend wire status string expected by `driver_heartbeat` and presence REST APIs.
  final String wireValue;
}

class LocationValidationResult {
  const LocationValidationResult({
    required this.accepted,
    this.reason,
  });

  final bool accepted;
  final String? reason;

  static const LocationValidationResult ok =
      LocationValidationResult(accepted: true);
}

/// Validates GPS coordinates, freshness window, clock skew, and monotonicity.
///
/// Prevents delayed/buffered fixes or stale `getLastKnownPosition()` entries
/// from masquerading as live positions.
class LocationFreshnessValidator {
  LocationFreshnessValidator({
    this.maxAge = const Duration(seconds: 60),
    this.maxFutureSkew = const Duration(seconds: 30),
  });

  final Duration maxAge;
  final Duration maxFutureSkew;

  DateTime? _lastAcceptedTimestampUtc;

  DateTime? get lastAcceptedTimestampUtc => _lastAcceptedTimestampUtc;

  static bool isValidCoordinate(double lat, double lng) {
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
    if (lat == 0 && lng == 0) return false;
    return true;
  }

  LocationValidationResult validate({
    required double lat,
    required double lng,
    required DateTime timestamp,
    required DateTime now,
    bool updateWatermark = true,
  }) {
    if (!isValidCoordinate(lat, lng)) {
      return const LocationValidationResult(
        accepted: false,
        reason: 'invalid_coordinates',
      );
    }

    final tsUtc = timestamp.toUtc();
    final nowUtc = now.toUtc();

    if (tsUtc.isAfter(nowUtc.add(maxFutureSkew))) {
      return const LocationValidationResult(
        accepted: false,
        reason: 'future_timestamp',
      );
    }

    if (nowUtc.difference(tsUtc) > maxAge) {
      return const LocationValidationResult(
        accepted: false,
        reason: 'stale_timestamp',
      );
    }

    final prev = _lastAcceptedTimestampUtc;
    if (prev != null && !tsUtc.isAfter(prev)) {
      return const LocationValidationResult(
        accepted: false,
        reason: 'out_of_order',
      );
    }

    if (updateWatermark) {
      _lastAcceptedTimestampUtc = tsUtc;
    }
    return LocationValidationResult.ok;
  }

  void reset() {
    _lastAcceptedTimestampUtc = null;
  }
}
