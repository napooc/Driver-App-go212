import 'package:material_ui/material_ui.dart';
import 'package:driver_app/core/constants/app_colors.dart';

// ── Service Types ──
enum ServiceType { goRide, goBike, goWash, goSend, goClean, goEat }

extension ServiceTypeX on ServiceType {
  String get label => switch (this) { ServiceType.goRide => 'GoRide', ServiceType.goBike => 'GoBike', ServiceType.goWash => 'GoWash', ServiceType.goSend => 'GoSend', ServiceType.goClean => 'GoClean', ServiceType.goEat => 'GoEat' };
  IconData get icon => switch (this) { ServiceType.goRide => Icons.two_wheeler_rounded, ServiceType.goBike => Icons.pedal_bike_rounded, ServiceType.goWash => Icons.water_drop_rounded, ServiceType.goSend => Icons.inventory_2_rounded, ServiceType.goClean => Icons.cleaning_services_rounded, ServiceType.goEat => Icons.delivery_dining_rounded };
  Color get color => switch (this) { ServiceType.goRide => AppColors.goRide, ServiceType.goBike => AppColors.goBike, ServiceType.goWash => AppColors.goWash, ServiceType.goSend => AppColors.goSend, ServiceType.goClean => AppColors.goClean, ServiceType.goEat => AppColors.goEat };
}

// ── Mission Status ──
enum MissionStatus { pending, active, completed, refused }

extension MissionStatusX on MissionStatus {
  String get label => switch (this) { MissionStatus.pending => 'En attente', MissionStatus.active => 'En cours', MissionStatus.completed => 'Terminée', MissionStatus.refused => 'Refusée' };
  Color get color => switch (this) { MissionStatus.pending => AppColors.warning, MissionStatus.active => AppColors.info, MissionStatus.completed => AppColors.success, MissionStatus.refused => AppColors.danger };
}

// ── Delivery Steps ──
enum DeliveryStep { accepted, enRoute, arrived, delivered }

extension DeliveryStepX on DeliveryStep {
  String get label => switch (this) { DeliveryStep.accepted => 'Acceptée', DeliveryStep.enRoute => 'En route', DeliveryStep.arrived => 'Arrivé', DeliveryStep.delivered => 'Livré' };
  IconData get icon => switch (this) { DeliveryStep.accepted => Icons.check_circle_rounded, DeliveryStep.enRoute => Icons.navigation_rounded, DeliveryStep.arrived => Icons.place_rounded, DeliveryStep.delivered => Icons.verified_rounded };
  int get stepIndex => switch (this) { DeliveryStep.accepted => 0, DeliveryStep.enRoute => 1, DeliveryStep.arrived => 2, DeliveryStep.delivered => 3 };
}

// ── Chat Message ──
class ChatMessage {
  final String id, text;
  final bool isFromDriver;
  final DateTime timestamp;
  ChatMessage({required this.id, required this.text, required this.isFromDriver, required this.timestamp});
}

// ── Mission Model ──
class Mission {
  final String id;
  final ServiceType service;
  final String clientName, clientPhone, pickupAddress, destinationAddress;
  final DateTime scheduledTime;
  final double price, distance;
  int estimatedMinutes;
  MissionStatus status;
  DeliveryStep currentStep;
  List<ChatMessage> chatMessages;
  DateTime? acceptedAt, enRouteAt;
  // Real client GPS — set when socket delivers client_location event
  double? clientLat, clientLng;
  // GoEat GPS coordinates — pickup (restaurant) and delivery (client)
  double? pickupLat, pickupLng;
  double? deliveryLat, deliveryLng;
  // GoEat vendor-set prep time (for driver ETA countdown)
  int? estimatedPrepMinutes;
  DateTime? prepAcceptedAt;
  // GoEat raw order status string (confirmed / preparing / delivering)
  String? orderStatus;

  // Alias used in mission_tracking_screen for status checks
  String get status2 => orderStatus ?? '';

  Mission({required this.id, required this.service, required this.clientName, required this.clientPhone, required this.pickupAddress, required this.destinationAddress, required this.scheduledTime, required this.price, required this.distance, required this.estimatedMinutes, this.status = MissionStatus.pending, this.currentStep = DeliveryStep.accepted, List<ChatMessage>? chatMessages, this.acceptedAt, this.enRouteAt, this.clientLat, this.clientLng, this.pickupLat, this.pickupLng, this.deliveryLat, this.deliveryLng, this.estimatedPrepMinutes, this.prepAcceptedAt, this.orderStatus}) : chatMessages = chatMessages ?? [];

  Mission copyWith({
    String? id,
    ServiceType? service,
    String? clientName,
    String? clientPhone,
    String? pickupAddress,
    String? destinationAddress,
    DateTime? scheduledTime,
    double? price,
    double? distance,
    int? estimatedMinutes,
    MissionStatus? status,
    DeliveryStep? currentStep,
    List<ChatMessage>? chatMessages,
    DateTime? acceptedAt,
    DateTime? enRouteAt,
    double? clientLat,
    double? clientLng,
    double? pickupLat,
    double? pickupLng,
    double? deliveryLat,
    double? deliveryLng,
    int? estimatedPrepMinutes,
    DateTime? prepAcceptedAt,
    String? orderStatus,
  }) =>
      Mission(
        id: id ?? this.id,
        service: service ?? this.service,
        clientName: clientName ?? this.clientName,
        clientPhone: clientPhone ?? this.clientPhone,
        pickupAddress: pickupAddress ?? this.pickupAddress,
        destinationAddress: destinationAddress ?? this.destinationAddress,
        scheduledTime: scheduledTime ?? this.scheduledTime,
        price: price ?? this.price,
        distance: distance ?? this.distance,
        estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
        status: status ?? this.status,
        currentStep: currentStep ?? this.currentStep,
        chatMessages: chatMessages ?? List<ChatMessage>.from(this.chatMessages),
        acceptedAt: acceptedAt ?? this.acceptedAt,
        enRouteAt: enRouteAt ?? this.enRouteAt,
        clientLat: clientLat ?? this.clientLat,
        clientLng: clientLng ?? this.clientLng,
        pickupLat: pickupLat ?? this.pickupLat,
        pickupLng: pickupLng ?? this.pickupLng,
        deliveryLat: deliveryLat ?? this.deliveryLat,
        deliveryLng: deliveryLng ?? this.deliveryLng,
        estimatedPrepMinutes: estimatedPrepMinutes ?? this.estimatedPrepMinutes,
        prepAcceptedAt: prepAcceptedAt ?? this.prepAcceptedAt,
        orderStatus: orderStatus ?? this.orderStatus,
      );
}

// ── Transaction ──
class Transaction {
  final String title;
  final double amount;
  final bool isCredit;
  final DateTime date;
  final IconData icon;
  Transaction({required this.title, required this.amount, required this.isCredit, required this.date, required this.icon});
}
