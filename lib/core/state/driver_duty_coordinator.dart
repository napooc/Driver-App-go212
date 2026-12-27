import 'package:driver_app/core/state/driver_availability_controller.dart';

/// Thin UI-agnostic facade delegating all shift/presence transitions to
/// [DriverAvailabilityController] (single source of truth).
///
/// Guarantees zero optimistic ONLINE transitions and preserves an explicit
/// working-shift API (`startShift` / `endShift`) completely separate from
/// automatic real-time connectivity.
class DriverDutyCoordinator {
  DriverDutyCoordinator({
    DriverAvailabilityController? availabilityController,
  }) : _availability =
            availabilityController ?? DriverAvailabilityController.instance;

  static final DriverDutyCoordinator instance = DriverDutyCoordinator();

  final DriverAvailabilityController _availability;

  /// Explicit working-shift start (`Démarrer mon service`).
  /// Succeeds ONLY with usable OS internet and authenticated server confirmation.
  Future<bool> startShift(String driverId) =>
      _availability.startShift(driverId);

  /// Explicit working-shift end (`Terminer mon service`).
  /// Always allowed locally even without internet (unless an active mission exists).
  Future<bool> endShift() => _availability.endShift();

  /// Backward-compatible wrapper delegating to [endShift].
  Future<bool> goOffline() => _availability.endShift();

  /// Revalidates availability against OS network + authenticated backend.
  /// Never activates ONLINE directly from cached/persisted state.
  Future<void> syncDutyOnStartup(String driverId) async {
    if (driverId.isEmpty) return;
    await _availability.revalidate(reason: 'sync_duty_startup');
  }
}
