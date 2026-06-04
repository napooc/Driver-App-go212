import 'package:driver_app/core/data/models.dart';

/// Global in-memory store for the single dev driver session.
/// Populated only by real socket events — no hardcoded mock data.
class DriverStore {
  DriverStore._();
  static final instance = DriverStore._();

  // ── Driver info (populated on login) ──────────
  String? driverId;
  String? driverName;
  String? driverPhone;
  String? driverEmail;
  double driverRating = 5.0;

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
  }

  // ── Mission list — populated from socket events only ──────────
  final List<Mission> missions = [];
  double totalEarnings = 0;

  int get totalCompleted =>
      missions.where((m) => m.status == MissionStatus.completed).length;

  void addMission(Mission m) {
    missions.removeWhere((e) => e.id == m.id);
    missions.insert(0, m);
  }

  void completeTop() {
    if (missions.isNotEmpty) {
      final m = missions.first;
      missions[0] = Mission(
        id: m.id, service: m.service, clientName: m.clientName,
        clientPhone: m.clientPhone, pickupAddress: m.pickupAddress,
        destinationAddress: m.destinationAddress, scheduledTime: m.scheduledTime,
        price: m.price, distance: m.distance, estimatedMinutes: m.estimatedMinutes,
        status: MissionStatus.completed, currentStep: m.currentStep,
      );
      totalEarnings += m.price;
    }
  }
}
