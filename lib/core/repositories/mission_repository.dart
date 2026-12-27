import 'dart:convert';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/network/driver_api_client.dart';

class ActiveGoWashSnapshot {
  const ActiveGoWashSnapshot({
    this.activeMissions = const [],
    this.pendingOffers = const [],
  });

  final List<Mission> activeMissions;
  final List<Map<String, dynamic>> pendingOffers;
}

class MissionAcceptResult {
  const MissionAcceptResult({
    required this.success,
    this.mission,
    this.errorMessage,
    this.alreadyClaimed = false,
    this.unauthorized = false,
  });

  final bool success;
  final Mission? mission;
  final String? errorMessage;
  final bool alreadyClaimed;
  final bool unauthorized;
}

class MissionStatusResult {
  const MissionStatusResult({
    required this.success,
    this.errorMessage,
  });

  final bool success;
  final String? errorMessage;
}

class OtpVerifyResult {
  const OtpVerifyResult({
    required this.verified,
    this.locked = false,
    this.errorMessage,
  });

  final bool verified;
  final bool locked;
  final String? errorMessage;
}

/// Pure repository for GoWash and GoEat active missions, pending offers,
/// atomic accept/reject, status transitions, and OTP verification.
class MissionRepository {
  MissionRepository({DriverApiClient? apiClient})
      : _api = apiClient ?? DriverApiClient.instance;

  static final MissionRepository instance = MissionRepository();

  final DriverApiClient _api;
  final Map<String, Future<MissionAcceptResult>> _inFlightAccepts = {};

  static const List<String> _expiryKeys = [
    'offerExpiresAt',
    'offer_expires_at',
    'expiresAt',
    'expires_at',
    'serverNow',
    'server_now',
    'serverTime',
    'server_time',
    'offerTtlSeconds',
    'offer_ttl_seconds',
    'timeoutSeconds',
    'timeout_seconds',
    'remainingSeconds',
    'remaining_seconds',
    'timestamp',
  ];

  void _copyExpiryKeys(Map source, Map<String, dynamic> target) {
    for (final key in _expiryKeys) {
      if (source.containsKey(key) && source[key] != null) {
        target[key] = source[key];
      }
    }
  }

  /// Fetches GoWash active bookings and separates fresh offers vs in-progress.
  Future<ActiveGoWashSnapshot> fetchActiveGoWashMissions() async {
    final res = await _api.get(
      '/api/v1/gowash/driver/bookings/active',
      timeout: const Duration(seconds: 8),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur GoWash (${res.statusCode})');
    }

    final decoded = jsonDecode(res.body);
    final rows = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : const [];

    final activeMissions = <Mission>[];
    final pendingOffers = <Map<String, dynamic>>[];

    for (final raw in rows) {
      if (raw is! Map) continue;
      final id = raw['id']?.toString() ?? '';
      final status = raw['status']?.toString() ?? '';
      if (id.isEmpty) continue;

      if (status == 'pending' ||
          status == 'accepted' ||
          status == 'assigning') {
        final offer = <String, dynamic>{
          'bookingId': id,
          'pack_name': raw['pack_name'],
          'vehicle_type': raw['vehicle_type'],
          'brand_name': raw['brand_name'],
          'price': raw['price'],
          'client_name': raw['client_name'],
          'client_phone': raw['client_phone'],
          'selected_date': raw['selected_date'],
          'selected_time': raw['selected_time'],
        };
        _copyExpiryKeys(raw, offer);
        pendingOffers.add(offer);
      } else {
        final createdAt = DateTime.tryParse(raw['created_at']?.toString() ?? '') ??
            DateTime.now();
        final step = switch (status) {
          'enroute' => DeliveryStep.enRoute,
          'surplace' => DeliveryStep.arrived,
          'washing' => DeliveryStep.delivered,
          _ => DeliveryStep.accepted,
        };
        activeMissions.add(
          Mission(
            id: id,
            service: ServiceType.goWash,
            clientName: raw['client_name']?.toString() ?? 'Client GoWash',
            clientPhone: raw['client_phone']?.toString() ?? '',
            pickupAddress: 'Pack ${raw['pack_name'] ?? 'Basic'}',
            destinationAddress: 'Sur place · Casablanca',
            scheduledTime: createdAt,
            price: double.tryParse(raw['price']?.toString() ?? '0') ?? 0.0,
            distance: 2.5,
            estimatedMinutes: 5,
            status: MissionStatus.active,
            currentStep: step,
            orderStatus: status,
          ),
        );
      }
    }

    return ActiveGoWashSnapshot(
      activeMissions: activeMissions,
      pendingOffers: pendingOffers,
    );
  }

  /// Restores the driver's currently active GoEat delivery after app restart.
  Future<Mission?> fetchActiveGoEatMission() async {
    final res = await _api.get(
      '/api/goeat/driver/my-delivery',
      timeout: const Duration(seconds: 8),
    );
    if (res.statusCode != 200) {
      throw Exception('Erreur GoEat (${res.statusCode})');
    }

    final decoded = jsonDecode(res.body);
    final raw = decoded is Map ? decoded['data'] : null;
    if (raw is! Map) return null;

    final orderId = raw['id']?.toString() ?? raw['orderId']?.toString() ?? '';
    if (orderId.isEmpty) return null;

    final status = raw['status']?.toString() ?? 'delivering';
    final restName = raw['restaurant_name']?.toString() ?? 'Restaurant GoEat';
    final restAddr = raw['restaurant_address']?.toString() ?? '';
    final delivLat = double.tryParse(raw['delivery_lat']?.toString() ?? '');
    final delivLng = double.tryParse(raw['delivery_lng']?.toString() ?? '');
    final pickupLat = double.tryParse(raw['restaurant_lat']?.toString() ?? '');
    final pickupLng = double.tryParse(raw['restaurant_lng']?.toString() ?? '');
    final prepMins =
        int.tryParse(raw['estimated_prep_minutes']?.toString() ?? '');
    final prepAcceptedAt = raw['prep_accepted_at'] != null
        ? DateTime.tryParse(raw['prep_accepted_at'].toString())
        : null;

    return Mission(
      id: orderId,
      service: ServiceType.goEat,
      clientName: raw['client_name']?.toString() ?? 'Client',
      clientPhone: raw['client_phone']?.toString() ?? '',
      pickupAddress: restName + (restAddr.isNotEmpty ? ' · $restAddr' : ''),
      destinationAddress:
          raw['delivery_address']?.toString() ?? 'Adresse livraison',
      scheduledTime:
          DateTime.tryParse(raw['created_at']?.toString() ?? '') ??
              DateTime.now(),
      price: double.tryParse(
            raw['delivery_fee']?.toString() ??
                raw['total_price']?.toString() ??
                '0',
          ) ??
          0.0,
      distance: 3.5,
      estimatedMinutes: 20,
      status: MissionStatus.active,
      currentStep: status == 'pending_verification'
          ? DeliveryStep.arrived
          : DeliveryStep.enRoute,
      orderStatus: status,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      deliveryLat: delivLat,
      deliveryLng: delivLng,
      clientLat: delivLat,
      clientLng: delivLng,
      estimatedPrepMinutes: prepMins,
      prepAcceptedAt: prepAcceptedAt,
    );
  }

  /// Fetches pending GoEat orders normalized to match socket event keys.
  Future<List<Map<String, dynamic>>> fetchPendingGoEatOffers() async {
    final res = await _api.get(
      '/api/goeat/driver/pending-orders',
      timeout: const Duration(seconds: 8),
    );
    if (res.statusCode != 200) return const [];

    final decoded = jsonDecode(res.body);
    final rows = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : const [];

    final offers = <Map<String, dynamic>>[];
    for (final raw in rows) {
      if (raw is! Map) continue;
      final orderId = raw['id']?.toString() ?? raw['orderId']?.toString() ?? '';
      if (orderId.isEmpty) continue;

      final offer = <String, dynamic>{
        'orderId': orderId,
        'restaurantName': raw['restaurant_name'] ?? raw['restaurantName'],
        'restaurantAddress':
            raw['restaurant_address'] ?? raw['restaurantAddress'],
        'deliveryAddress': raw['delivery_address'] ?? raw['deliveryAddress'],
        'restaurantLat': raw['restaurant_lat'] ?? raw['restaurantLat'],
        'restaurantLng': raw['restaurant_lng'] ?? raw['restaurantLng'],
        'deliveryLat': raw['delivery_lat'] ?? raw['deliveryLat'],
        'deliveryLng': raw['delivery_lng'] ?? raw['deliveryLng'],
        'clientName': raw['client_name'] ?? raw['clientName'],
        'clientPhone': raw['client_phone'] ?? raw['clientPhone'],
        'total': raw['total_price'] ?? raw['total'] ?? raw['delivery_fee'],
        'items': raw['items'],
      };
      _copyExpiryKeys(raw, offer);
      offers.add(offer);
    }
    return offers;
  }

  /// Accepts a GoWash booking after server confirmation (single-flight per ID).
  Future<MissionAcceptResult> acceptGoWash(Map<String, dynamic> data) {
    final bookingId = data['bookingId']?.toString() ?? '';
    if (bookingId.isEmpty) {
      return Future.value(const MissionAcceptResult(
        success: false,
        errorMessage: 'Identifiant de mission manquant.',
      ));
    }

    final key = 'gowash:$bookingId';
    final existing = _inFlightAccepts[key];
    if (existing != null) return existing;

    final future = _acceptGoWashInternal(bookingId, data);
    _inFlightAccepts[key] = future;
    return future.whenComplete(() => _inFlightAccepts.remove(key));
  }

  Future<MissionAcceptResult> _acceptGoWashInternal(
    String bookingId,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _api.patch(
        '/api/v1/gowash/booking/$bookingId/status',
        body: {'status': 'accepted'},
        timeout: const Duration(seconds: 10),
      );

      if (res.statusCode == 409) {
        return const MissionAcceptResult(
          success: false,
          alreadyClaimed: true,
          errorMessage: 'Mission déjà prise ou annulée.',
        );
      }
      if (res.statusCode == 401) {
        return const MissionAcceptResult(
          success: false,
          unauthorized: true,
          errorMessage: 'Session expirée — reconnectez-vous.',
        );
      }
      if (res.statusCode != 200) {
        return MissionAcceptResult(
          success: false,
          errorMessage: _extractError(res.body, 'Erreur serveur (${res.statusCode})'),
        );
      }

      final price = double.tryParse(data['price']?.toString() ?? '0') ?? 0.0;
      final mission = Mission(
        id: bookingId,
        service: ServiceType.goWash,
        clientName: data['client_name']?.toString() ?? 'Client GoWash',
        clientPhone: data['client_phone']?.toString() ?? '',
        pickupAddress:
            'Pack ${data['pack_name'] ?? 'Basic'} · ${data['vehicle_type'] ?? ''}',
        destinationAddress: 'Sur place · Casablanca',
        scheduledTime: DateTime.now(),
        price: price,
        distance: 2.5,
        estimatedMinutes: 5,
        status: MissionStatus.active,
        currentStep: DeliveryStep.accepted,
        orderStatus: 'accepted',
      );
      return MissionAcceptResult(success: true, mission: mission);
    } catch (_) {
      return const MissionAcceptResult(
        success: false,
        errorMessage: 'Erreur réseau — vérifiez votre connexion.',
      );
    }
  }

  Future<void> rejectGoWash(String bookingId) async {
    if (bookingId.isEmpty) return;
    try {
      await _api.post(
        '/api/v1/gowash/booking/$bookingId/unassign',
        timeout: const Duration(seconds: 8),
      );
    } catch (_) {}
  }

  /// Atomically accepts a GoEat delivery (single-flight per ID; `409` if claimed).
  Future<MissionAcceptResult> acceptGoEat(Map<String, dynamic> data) {
    final orderId = data['orderId']?.toString() ?? '';
    if (orderId.isEmpty) {
      return Future.value(const MissionAcceptResult(
        success: false,
        errorMessage: 'Identifiant de commande manquant.',
      ));
    }

    final key = 'goeat:$orderId';
    final existing = _inFlightAccepts[key];
    if (existing != null) return existing;

    final future = _acceptGoEatInternal(orderId, data);
    _inFlightAccepts[key] = future;
    return future.whenComplete(() => _inFlightAccepts.remove(key));
  }

  Future<MissionAcceptResult> _acceptGoEatInternal(
    String orderId,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _api.post(
        '/api/goeat/driver/accept/$orderId',
        timeout: const Duration(seconds: 10),
      );

      if (res.statusCode == 409) {
        return const MissionAcceptResult(
          success: false,
          alreadyClaimed: true,
          errorMessage: 'Déjà pris par un autre livreur.',
        );
      }
      if (res.statusCode == 401) {
        return const MissionAcceptResult(
          success: false,
          unauthorized: true,
          errorMessage: 'Session expirée — reconnectez-vous.',
        );
      }
      if (res.statusCode != 200) {
        return MissionAcceptResult(
          success: false,
          errorMessage:
              _extractError(res.body, 'Erreur serveur (${res.statusCode})'),
        );
      }

      final restName = data['restaurantName']?.toString() ?? 'Restaurant GoEat';
      final restAddr = data['restaurantAddress']?.toString() ?? '';
      final delivAddr =
          data['deliveryAddress']?.toString() ?? 'Adresse livraison';
      final total = double.tryParse(data['total']?.toString() ?? '0') ?? 0.0;
      final pickupLat = double.tryParse(data['restaurantLat']?.toString() ?? '');
      final pickupLng = double.tryParse(data['restaurantLng']?.toString() ?? '');
      final delivLat = double.tryParse(data['deliveryLat']?.toString() ?? '');
      final delivLng = double.tryParse(data['deliveryLng']?.toString() ?? '');

      final mission = Mission(
        id: orderId,
        service: ServiceType.goEat,
        clientName: data['clientName']?.toString() ?? 'Client',
        clientPhone: data['clientPhone']?.toString() ?? '',
        pickupAddress: restName + (restAddr.isNotEmpty ? ' $restAddr' : ''),
        destinationAddress: delivAddr,
        scheduledTime: DateTime.now(),
        price: total,
        distance: 3.5,
        estimatedMinutes: 20,
        status: MissionStatus.active,
        currentStep: DeliveryStep.accepted,
        orderStatus: 'confirmed',
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        deliveryLat: delivLat,
        deliveryLng: delivLng,
        clientLat: delivLat,
        clientLng: delivLng,
      );
      return MissionAcceptResult(success: true, mission: mission);
    } catch (_) {
      return const MissionAcceptResult(
        success: false,
        errorMessage: 'Erreur réseau — vérifiez votre connexion.',
      );
    }
  }

  /// Sends a mission status transition through the centralized 401-aware client.
  Future<MissionStatusResult> updateMissionStatus({
    required ServiceType service,
    required String missionId,
    required String status,
  }) async {
    final path = service == ServiceType.goEat
        ? '/api/goeat/driver/orders/$missionId/status'
        : '/api/v1/gowash/booking/$missionId/status';
    try {
      final res = await _api.patch(
        path,
        body: {'status': status},
        timeout: const Duration(seconds: 10),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return const MissionStatusResult(success: true);
      }
      return MissionStatusResult(
        success: false,
        errorMessage:
            _extractError(res.body, 'Erreur serveur (${res.statusCode})'),
      );
    } catch (_) {
      return const MissionStatusResult(
        success: false,
        errorMessage: 'Erreur réseau lors de la mise à jour du statut.',
      );
    }
  }

  /// Verifies a 5-digit GoEat delivery OTP with lockout handling.
  Future<OtpVerifyResult> verifyGoEatOtp({
    required String orderId,
    required String otp,
  }) async {
    try {
      final res = await _api.post(
        '/api/goeat/driver/orders/$orderId/verify-otp',
        body: {'otp': otp},
        timeout: const Duration(seconds: 10),
      );

      Map<String, dynamic> body;
      try {
        final decoded = jsonDecode(res.body);
        body = decoded is Map<String, dynamic>
            ? decoded
            : (decoded is Map ? Map<String, dynamic>.from(decoded) : {});
      } catch (_) {
        return const OtpVerifyResult(
          verified: false,
          errorMessage: 'Réponse invalide du serveur',
        );
      }

      if (res.statusCode == 200 && body['verified'] == true) {
        return const OtpVerifyResult(verified: true);
      }

      final code = body['code']?.toString() ?? '';
      if (code == 'OTP_LOCKED' || res.statusCode == 429) {
        return const OtpVerifyResult(
          verified: false,
          locked: true,
          errorMessage: 'Commande verrouillée — contactez l\'admin',
        );
      }
      return OtpVerifyResult(
        verified: false,
        errorMessage:
            body['message'] is String ? body['message'] as String : 'Code incorrect',
      );
    } catch (_) {
      return const OtpVerifyResult(
        verified: false,
        errorMessage: 'Erreur réseau — réessayez',
      );
    }
  }

  static String _extractError(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['message'] is String) {
        return decoded['message'] as String;
      }
    } catch (_) {}
    return fallback;
  }
}
