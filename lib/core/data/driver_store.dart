import 'package:driver_app/core/data/models.dart';

import 'package:flutter/foundation.dart';

/// Global in-memory store for the single dev driver session.
/// Populated only by real socket events — no hardcoded mock data.
class DriverStore extends ChangeNotifier {
  DriverStore._();
  static final instance = DriverStore._();

  // ── Driver info (populated on login) ──────────
  String? driverId;
  String? driverName;
  String? driverPhone;
  String? driverEmail;
  double driverRating = 5.0;
  bool _isOnline = false;

  bool get isOnline => _isOnline;

  /// Updated exclusively by [DriverAvailabilityController] after real
  /// OS connectivity and authenticated server confirmation.
  /// Never call directly from UI toggles, login, or persisted storage.
  void applyConfirmedOnline(bool value) {
    if (_isOnline == value) return;
    _isOnline = value;
    notifyListeners();
  }

  void setDriverInfo({
    required String id,
    required String name,
    required String phone,
    String? email,
  }) {
    driverId = id;
    driverName = name;
    driverPhone = phone;
    driverEmail = email;
    notifyListeners();
  }

  // ── Mission list — populated from socket events and API ──────────
  final List<Mission> missions = [];
  double totalEarnings = 0;

  int get totalCompleted =>
      missions.where((m) => m.status == MissionStatus.completed).length;

  void addMission(Mission m) {
    missions.removeWhere((e) => e.id == m.id);
    missions.insert(0, m);
    notifyListeners();
  }

  void removeMission(String id) {
    missions.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  /// Replaces active missions of [service] with server truth without touching
  /// other services or completed history entries.
  void syncServiceMissions(
    ServiceType service,
    List<Mission> activeFromServer,
  ) {
    final serverIds = activeFromServer.map((m) => m.id).toSet();
    missions.removeWhere(
      (existing) =>
          existing.service == service &&
          existing.status == MissionStatus.active &&
          !serverIds.contains(existing.id),
    );
    for (final m in activeFromServer) {
      missions.removeWhere((e) => e.id == m.id);
      missions.insert(0, m);
    }
    notifyListeners();
  }

  void updateMissionStatus(String id, MissionStatus status, DeliveryStep step) {
    final idx = missions.indexWhere((m) => m.id == id);
    if (idx != -1) {
      missions[idx] = missions[idx].copyWith(
        status: status,
        currentStep: step,
      );
      notifyListeners();
    }
  }

  void completeTop() {
    if (missions.isNotEmpty) {
      final m = missions.first;
      missions[0] = m.copyWith(status: MissionStatus.completed);
      totalEarnings += m.price;
      notifyListeners();
    }
  }

  /// Clears all in-memory session state on logout or session expiry.
  void clear() {
    driverId = null;
    driverName = null;
    driverPhone = null;
    driverEmail = null;
    driverRating = 5.0;
    _isOnline = false;
    missions.clear();
    totalEarnings = 0;
    notifyListeners();
  }
}
