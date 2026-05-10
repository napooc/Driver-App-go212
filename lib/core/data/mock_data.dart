import 'package:driver_app/features/missions/models/mission_model.dart';

/// Mock data for the Driver app (to be replaced with real API data later)
class MockData {
  MockData._();

  static double driverBalance = 1250.00;
  static String driverName = 'Mohammed K.';
  static String driverPhone = '+212 6 12 34 56 78';
  static double driverRating = 4.8;
  static int totalTrips = 342;

  static List<Mission> missions = [
    // ── Active mission (GoRide - en cours) ──
    Mission(
      id: 'M001',
      type: MissionType.goRide,
      clientName: 'Ahmed Bennani',
      clientPhone: '+212 6 11 22 33 44',
      pickupAddress: 'Bd Mohammed V, Casablanca',
      destinationAddress: 'Aéroport Mohammed V',
      scheduledTime: DateTime.now().subtract(const Duration(minutes: 10)),
      price: 180.0,
      status: MissionStatus.active,
      currentStep: DeliveryStep.enRoute,
      estimatedMinutes: 18,
      chatMessages: [
        ChatMessage(
          id: 'c1',
          text: 'Bonjour, je suis en route vers vous.',
          isFromDriver: true,
          timestamp: DateTime.now().subtract(const Duration(minutes: 8)),
        ),
        ChatMessage(
          id: 'c2',
          text: 'D\'accord merci, je vous attends devant l\'entrée.',
          isFromDriver: false,
          timestamp: DateTime.now().subtract(const Duration(minutes: 6)),
        ),
        ChatMessage(
          id: 'c3',
          text: 'Parfait, j\'arrive dans environ 10 minutes.',
          isFromDriver: true,
          timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
      ],
    ),

    // ── Pending missions ──
    Mission(
      id: 'M002',
      type: MissionType.livraison,
      clientName: 'Fatima Zahra',
      clientPhone: '+212 6 55 66 77 88',
      pickupAddress: 'Restaurant La Table, Maarif',
      destinationAddress: 'Résidence Yasmine, Anfa',
      scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
      price: 45.0,
      status: MissionStatus.pending,
      estimatedMinutes: 22,
    ),
    Mission(
      id: 'M006',
      type: MissionType.goRide,
      clientName: 'Karim Fassi',
      clientPhone: '+212 6 77 88 99 00',
      pickupAddress: 'Twin Center, Maarif',
      destinationAddress: 'Mosquée Hassan II',
      scheduledTime: DateTime.now().add(const Duration(hours: 1)),
      price: 55.0,
      status: MissionStatus.pending,
      estimatedMinutes: 15,
    ),

    // ── Completed missions (historique) ──
    Mission(
      id: 'M003',
      type: MissionType.recuperation,
      clientName: 'Youssef Alami',
      clientPhone: '+212 6 99 88 77 66',
      pickupAddress: 'Zara, Morocco Mall',
      destinationAddress: 'Rue Ibn Batouta, Gauthier',
      scheduledTime: DateTime.now().subtract(const Duration(hours: 2)),
      price: 60.0,
      status: MissionStatus.completed,
      currentStep: DeliveryStep.delivered,
      estimatedMinutes: 0,
    ),
    Mission(
      id: 'M004',
      type: MissionType.goRide,
      clientName: 'Amina Tazi',
      clientPhone: '+212 6 44 33 22 11',
      pickupAddress: 'Gare Casa-Voyageurs',
      destinationAddress: 'Hôtel Hyatt, Corniche',
      scheduledTime: DateTime.now().subtract(const Duration(hours: 3)),
      price: 95.0,
      status: MissionStatus.completed,
      currentStep: DeliveryStep.delivered,
      estimatedMinutes: 0,
    ),
    Mission(
      id: 'M005',
      type: MissionType.livraison,
      clientName: 'Omar Idrissi',
      clientPhone: '+212 6 22 11 00 99',
      pickupAddress: 'Pharmacie Pasteur, Bd Zerktouni',
      destinationAddress: 'Clinique Al Hayat, Ain Diab',
      scheduledTime: DateTime.now().subtract(const Duration(hours: 5)),
      price: 35.0,
      status: MissionStatus.completed,
      currentStep: DeliveryStep.delivered,
      estimatedMinutes: 0,
    ),
    Mission(
      id: 'M007',
      type: MissionType.recuperation,
      clientName: 'Salma Chraibi',
      clientPhone: '+212 6 33 44 55 66',
      pickupAddress: 'Decathlon, Ain Sebaa',
      destinationAddress: 'Bd Al Massira, Hay Hassani',
      scheduledTime: DateTime.now().subtract(const Duration(hours: 8)),
      price: 70.0,
      status: MissionStatus.completed,
      currentStep: DeliveryStep.delivered,
      estimatedMinutes: 0,
    ),
  ];
}
