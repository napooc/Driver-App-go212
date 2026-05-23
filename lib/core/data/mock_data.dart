import 'package:flutter/material.dart';
import 'package:driver_app/core/data/models.dart';

class MockData {
  MockData._();

  // ── Driver Info ──
  static String driverName = 'Youssef';
  static String driverFullName = 'Youssef El Amrani';
  static String driverPhone = '+212 6 12 34 56 78';
  static String driverEmail = 'youssef@go212.ma';
  static String driverAddress = 'Bd Zerktouni, Casablanca';
  static String driverCIN = 'BK 456789';
  static double driverRating = 4.9;
  static int totalTrips = 342;
  static double driverBalance = 1250.00;
  static bool isOnline = true;

  // ── Missions ──
  static List<Mission> missions = [
    Mission(id: '#4587', service: ServiceType.goRide, clientName: 'Yassine B.', clientPhone: '+212 6 11 22 33 44', pickupAddress: 'Ain Diab, Casablanca', destinationAddress: 'Maarif, Casablanca', scheduledTime: DateTime.now().subtract(const Duration(minutes: 15)), price: 45.0, distance: 8.4, estimatedMinutes: 18, status: MissionStatus.active, currentStep: DeliveryStep.enRoute, acceptedAt: DateTime.now().subtract(const Duration(minutes: 13)), enRouteAt: DateTime.now().subtract(const Duration(minutes: 11)),
      chatMessages: [
        ChatMessage(id: 'c1', text: 'Bonjour, je suis là', isFromDriver: false, timestamp: DateTime.now().subtract(const Duration(minutes: 11))),
        ChatMessage(id: 'c2', text: 'Bonjour ! J\'arrive dans 2 min', isFromDriver: true, timestamp: DateTime.now().subtract(const Duration(minutes: 10))),
        ChatMessage(id: 'c3', text: 'D\'accord merci', isFromDriver: false, timestamp: DateTime.now().subtract(const Duration(minutes: 9))),
      ]),
    Mission(id: '#4588', service: ServiceType.goSend, clientName: 'Fatima Z.', clientPhone: '+212 6 55 66 77 88', pickupAddress: 'Gare Casa Voyageurs', destinationAddress: 'Sidi Maarouf', scheduledTime: DateTime.now().add(const Duration(minutes: 30)), price: 30.0, distance: 6.2, estimatedMinutes: 22, status: MissionStatus.pending),
    Mission(id: '#4589', service: ServiceType.goWash, clientName: 'Ahmed K.', clientPhone: '+212 6 99 88 77 66', pickupAddress: 'Lavage extérieur + intérieur', destinationAddress: 'Casablanca', scheduledTime: DateTime.now().add(const Duration(hours: 1)), price: 60.0, distance: 5.1, estimatedMinutes: 45, status: MissionStatus.pending),
    Mission(id: '#4590', service: ServiceType.goRide, clientName: 'Karim F.', clientPhone: '+212 6 77 88 99 00', pickupAddress: 'Twin Center, Maarif', destinationAddress: 'Mosquée Hassan II', scheduledTime: DateTime.now().add(const Duration(hours: 2)), price: 55.0, distance: 7.3, estimatedMinutes: 15, status: MissionStatus.pending),
    // Completed
    Mission(id: '#4580', service: ServiceType.goRide, clientName: 'Amina T.', clientPhone: '+212 6 44 33 22 11', pickupAddress: 'Gare Casa-Voyageurs', destinationAddress: 'Hôtel Hyatt, Corniche', scheduledTime: DateTime.now().subtract(const Duration(hours: 3)), price: 95.0, distance: 12.1, estimatedMinutes: 0, status: MissionStatus.completed, currentStep: DeliveryStep.delivered),
    Mission(id: '#4578', service: ServiceType.goSend, clientName: 'Omar I.', clientPhone: '+212 6 22 11 00 99', pickupAddress: 'Pharmacie Pasteur', destinationAddress: 'Clinique Al Hayat', scheduledTime: DateTime.now().subtract(const Duration(hours: 5)), price: 35.0, distance: 4.8, estimatedMinutes: 0, status: MissionStatus.completed, currentStep: DeliveryStep.delivered),
    Mission(id: '#4575', service: ServiceType.goWash, clientName: 'Salma C.', clientPhone: '+212 6 33 44 55 66', pickupAddress: 'Lavage complet', destinationAddress: 'Hay Hassani', scheduledTime: DateTime.now().subtract(const Duration(hours: 8)), price: 70.0, distance: 3.2, estimatedMinutes: 0, status: MissionStatus.completed, currentStep: DeliveryStep.delivered),
    Mission(id: '#4572', service: ServiceType.goBike, clientName: 'Rachid M.', clientPhone: '+212 6 12 98 76 54', pickupAddress: 'Bd Anfa', destinationAddress: 'Derb Sultan', scheduledTime: DateTime.now().subtract(const Duration(days: 1)), price: 25.0, distance: 3.5, estimatedMinutes: 0, status: MissionStatus.completed, currentStep: DeliveryStep.delivered),
  ];

  // ── Transactions ──
  static List<Transaction> transactions = [
    Transaction(title: 'Mission GoRide – Yassine B.', amount: 45.0, isCredit: true, date: DateTime.now().subtract(const Duration(hours: 1)), icon: Icons.two_wheeler_rounded),
    Transaction(title: 'Recharge compte', amount: 500.0, isCredit: true, date: DateTime.now().subtract(const Duration(days: 1)), icon: Icons.add_circle_rounded),
    Transaction(title: 'Commission GO212', amount: -27.0, isCredit: false, date: DateTime.now().subtract(const Duration(days: 1)), icon: Icons.receipt_long_rounded),
    Transaction(title: 'Mission GoSend – Omar', amount: 35.0, isCredit: true, date: DateTime.now().subtract(const Duration(days: 2)), icon: Icons.inventory_2_rounded),
    Transaction(title: 'Mission GoWash – Salma', amount: 70.0, isCredit: true, date: DateTime.now().subtract(const Duration(days: 3)), icon: Icons.water_drop_rounded),
    Transaction(title: 'Retrait', amount: -300.0, isCredit: false, date: DateTime.now().subtract(const Duration(days: 4)), icon: Icons.arrow_downward_rounded),
  ];

  // ── Quick Replies ──
  static const List<String> quickReplies = ["J'arrive", "Je suis là", "Problème", "OK", "J'arrive dans 2 min"];
}
