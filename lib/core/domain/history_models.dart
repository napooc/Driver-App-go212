// Pure Dart domain models for multi-service driver history.

class GoEatDeliveryRecord {
  const GoEatDeliveryRecord({
    required this.id,
    required this.status,
    required this.totalPrice,
    required this.deliveryFee,
    required this.deliveryAddress,
    required this.restaurantName,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    this.adminVerifiedAt,
    this.driverAcceptedAt,
  });

  final String id;
  final String status;
  final double totalPrice;
  final double deliveryFee;
  final String deliveryAddress;
  final String restaurantName;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final DateTime? adminVerifiedAt;
  final DateTime? driverAcceptedAt;

  factory GoEatDeliveryRecord.fromJson(Map<String, dynamic> j) =>
      GoEatDeliveryRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        totalPrice: double.tryParse(j['total_price']?.toString() ?? '0') ?? 0,
        deliveryFee: double.tryParse(j['delivery_fee']?.toString() ?? '0') ?? 0,
        deliveryAddress: j['delivery_address']?.toString() ?? '',
        restaurantName: j['restaurant_name']?.toString() ?? 'Restaurant',
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        adminVerifiedAt: j['admin_verified_at'] != null
            ? DateTime.tryParse(j['admin_verified_at'].toString())
            : null,
        driverAcceptedAt: j['driver_accepted_at'] != null
            ? DateTime.tryParse(j['driver_accepted_at'].toString())
            : null,
      );
}

class GoWashHistoryRecord {
  const GoWashHistoryRecord({
    required this.id,
    required this.status,
    required this.price,
    required this.vehicleType,
    required this.packName,
    this.brandName,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    required this.selectedDate,
    required this.selectedTime,
  });

  final String id;
  final String status;
  final double price;
  final String vehicleType;
  final String packName;
  final String? brandName;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final String selectedDate;
  final String selectedTime;

  factory GoWashHistoryRecord.fromJson(Map<String, dynamic> j) =>
      GoWashHistoryRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        price: double.tryParse(j['price']?.toString() ?? '0') ?? 0,
        vehicleType: j['vehicle_type']?.toString() ?? '',
        packName: j['pack_name']?.toString() ?? '',
        brandName: j['brand_name']?.toString(),
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        selectedDate: j['selected_date']?.toString() ?? '',
        selectedTime: j['selected_time']?.toString() ?? '',
      );
}

class GoRideHistoryRecord {
  const GoRideHistoryRecord({
    required this.id,
    required this.status,
    required this.totalPrice,
    required this.durationType,
    required this.durationQty,
    this.motoName,
    this.motoPlate,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    required this.startDate,
    required this.startTime,
  });

  final String id;
  final String status;
  final double totalPrice;
  final String durationType;
  final int durationQty;
  final String? motoName;
  final String? motoPlate;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final String startDate;
  final String startTime;

  factory GoRideHistoryRecord.fromJson(Map<String, dynamic> j) =>
      GoRideHistoryRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        totalPrice: double.tryParse(j['total_price']?.toString() ?? '0') ?? 0,
        durationType: j['duration_type']?.toString() ?? '',
        durationQty: int.tryParse(j['duration_qty']?.toString() ?? '1') ?? 1,
        motoName: j['moto_name']?.toString(),
        motoPlate: j['moto_plate']?.toString(),
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        startDate: j['start_date']?.toString() ?? '',
        startTime: j['start_time']?.toString() ?? '',
      );
}

class ServiceHistoryResult<T> {
  const ServiceHistoryResult({
    this.items = const [],
    this.unavailable = false,
    this.errorMessage,
  });

  final List<T> items;
  final bool unavailable;
  final String? errorMessage;
}

class DriverHistorySnapshot {
  const DriverHistorySnapshot({
    this.goEat = const ServiceHistoryResult(),
    this.goWash = const ServiceHistoryResult(),
    this.goRide = const ServiceHistoryResult(),
  });

  final ServiceHistoryResult<GoEatDeliveryRecord> goEat;
  final ServiceHistoryResult<GoWashHistoryRecord> goWash;
  final ServiceHistoryResult<GoRideHistoryRecord> goRide;

  int get totalCount =>
      (goEat.unavailable ? 0 : goEat.items.length) +
      (goWash.unavailable ? 0 : goWash.items.length) +
      (goRide.unavailable ? 0 : goRide.items.length);

  double get totalEarned =>
      (goEat.unavailable
          ? 0.0
          : goEat.items.fold(0.0, (s, d) => s + d.deliveryFee)) +
      (goWash.unavailable
          ? 0.0
          : goWash.items.fold(0.0, (s, w) => s + w.price)) +
      (goRide.unavailable
          ? 0.0
          : goRide.items.fold(0.0, (s, r) => s + r.totalPrice));

  bool get allUnavailable =>
      goEat.unavailable && goWash.unavailable && goRide.unavailable;

  bool get anyUnavailable =>
      goEat.unavailable || goWash.unavailable || goRide.unavailable;
}

enum HistoryStatusCategory {
  success,
  verification,
  inProgress,
  cancelled,
  neutral,
}

class HistoryStatusMeta {
  const HistoryStatusMeta({
    required this.label,
    required this.category,
  });

  final String label;
  final HistoryStatusCategory category;
}

/// Pure status label mapping across GoEat, GoWash, and GoRide.
HistoryStatusMeta mapHistoryStatus(String rawStatus) => switch (rawStatus) {
      'delivered' => const HistoryStatusMeta(
          label: 'Livré ✓',
          category: HistoryStatusCategory.success,
        ),
      'completed' || 'done' => const HistoryStatusMeta(
          label: 'Terminé ✓',
          category: HistoryStatusCategory.success,
        ),
      'ready' => const HistoryStatusMeta(
          label: 'Prêt',
          category: HistoryStatusCategory.success,
        ),
      'pending_verification' => const HistoryStatusMeta(
          label: '⏳ Vérification',
          category: HistoryStatusCategory.verification,
        ),
      'washing' => const HistoryStatusMeta(
          label: 'En lavage',
          category: HistoryStatusCategory.verification,
        ),
      'delivering' => const HistoryStatusMeta(
          label: 'En livraison',
          category: HistoryStatusCategory.inProgress,
        ),
      'enroute' || 'en_route' || 'active' => const HistoryStatusMeta(
          label: 'En cours',
          category: HistoryStatusCategory.inProgress,
        ),
      'surplace' || 'arrived' => const HistoryStatusMeta(
          label: 'Sur place',
          category: HistoryStatusCategory.inProgress,
        ),
      'preparing' => const HistoryStatusMeta(
          label: 'En préparation',
          category: HistoryStatusCategory.inProgress,
        ),
      'confirmed' || 'accepted' => const HistoryStatusMeta(
          label: 'Confirmée',
          category: HistoryStatusCategory.inProgress,
        ),
      'pending' => const HistoryStatusMeta(
          label: 'En attente',
          category: HistoryStatusCategory.neutral,
        ),
      'cancelled' => const HistoryStatusMeta(
          label: 'Annulé',
          category: HistoryStatusCategory.cancelled,
        ),
      _ => HistoryStatusMeta(
          label: rawStatus,
          category: HistoryStatusCategory.neutral,
        ),
    };
