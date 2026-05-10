import 'package:flutter/material.dart';
import 'package:driver_app/core/constants/app_constants.dart';
import 'package:driver_app/core/theme/app_theme.dart';

// ── Mission Types ────────────────────────────────────────────
enum MissionType { goRide, livraison, recuperation }

// ── Mission Status ───────────────────────────────────────────
enum MissionStatus { pending, active, completed, refused }

// ── Delivery Progress Steps ──────────────────────────────────
enum DeliveryStep { accepted, enRoute, arrived, delivered }

extension DeliveryStepX on DeliveryStep {
  String get label {
    switch (this) {
      case DeliveryStep.accepted:
        return 'Acceptée';
      case DeliveryStep.enRoute:
        return 'En route';
      case DeliveryStep.arrived:
        return 'Arrivé';
      case DeliveryStep.delivered:
        return 'Livré';
    }
  }

  IconData get icon {
    switch (this) {
      case DeliveryStep.accepted:
        return Icons.check_circle_rounded;
      case DeliveryStep.enRoute:
        return Icons.two_wheeler_rounded;
      case DeliveryStep.arrived:
        return Icons.place_rounded;
      case DeliveryStep.delivered:
        return Icons.verified_rounded;
    }
  }

  int get index {
    switch (this) {
      case DeliveryStep.accepted:
        return 0;
      case DeliveryStep.enRoute:
        return 1;
      case DeliveryStep.arrived:
        return 2;
      case DeliveryStep.delivered:
        return 3;
    }
  }
}

// ── Mission Type Extensions ──────────────────────────────────
extension MissionTypeX on MissionType {
  String get label {
    switch (this) {
      case MissionType.goRide:
        return AppConstants.missionGoRide;
      case MissionType.livraison:
        return AppConstants.missionLivraison;
      case MissionType.recuperation:
        return AppConstants.missionRecuperation;
    }
  }

  IconData get icon {
    switch (this) {
      case MissionType.goRide:
        return Icons.two_wheeler_rounded;
      case MissionType.livraison:
        return Icons.local_shipping_rounded;
      case MissionType.recuperation:
        return Icons.inventory_2_rounded;
    }
  }

  Color get color {
    switch (this) {
      case MissionType.goRide:
        return AppTheme.primaryGreen;
      case MissionType.livraison:
        return AppTheme.statusActive;
      case MissionType.recuperation:
        return AppTheme.statusPending;
    }
  }
}

// ── Mission Status Extensions ────────────────────────────────
extension MissionStatusX on MissionStatus {
  String get label {
    switch (this) {
      case MissionStatus.pending:
        return AppConstants.statusPending;
      case MissionStatus.active:
        return AppConstants.statusActive;
      case MissionStatus.completed:
        return AppConstants.statusCompleted;
      case MissionStatus.refused:
        return AppConstants.statusRefused;
    }
  }

  Color get color {
    switch (this) {
      case MissionStatus.pending:
        return AppTheme.statusPending;
      case MissionStatus.active:
        return AppTheme.statusActive;
      case MissionStatus.completed:
        return AppTheme.statusCompleted;
      case MissionStatus.refused:
        return AppTheme.statusRefused;
    }
  }

  Color get backgroundColor {
    return color.withOpacity(0.12);
  }
}

// ── Chat Message Model ───────────────────────────────────────
class ChatMessage {
  final String id;
  final String text;
  final bool isFromDriver;
  final DateTime timestamp;

  ChatMessage({
    required this.id,
    required this.text,
    required this.isFromDriver,
    required this.timestamp,
  });
}

// ── Mission Model ────────────────────────────────────────────
class Mission {
  final String id;
  final MissionType type;
  final String clientName;
  final String clientPhone;
  final String pickupAddress;
  final String destinationAddress;
  final DateTime scheduledTime;
  final double price;
  MissionStatus status;

  // Tracking fields
  DeliveryStep currentStep;
  int estimatedMinutes;

  // Chat messages
  List<ChatMessage> chatMessages;

  Mission({
    required this.id,
    required this.type,
    required this.clientName,
    required this.clientPhone,
    required this.pickupAddress,
    required this.destinationAddress,
    required this.scheduledTime,
    required this.price,
    this.status = MissionStatus.pending,
    this.currentStep = DeliveryStep.accepted,
    this.estimatedMinutes = 15,
    List<ChatMessage>? chatMessages,
  }) : chatMessages = chatMessages ?? [];
}
