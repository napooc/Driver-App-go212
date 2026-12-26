import 'dart:async';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/repositories/mission_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// GO212 Driver Socket Service — Singleton.
/// Dual-layer notification:
///   Layer 1: Socket.IO real-time (`booking_assigned`, `goeat_delivery_request`)
///   Layer 2: HTTP polling every 20s via [MissionRepository] (401-refresh aware)
class DriverSocketService {
  DriverSocketService._();
  static final instance = DriverSocketService._();

  io.Socket? _socket;
  StreamSubscription<Position>? _positionStream;
  Timer? _pollTimer;
  Timer? _locationTimer;
  Position? _lastPosition;

  bool _connected = false;
  String? _driverId;
  String? _activeBookingId;

  MissionOfferCoordinator get _offers => MissionOfferCoordinator.instance;

  bool get isConnected => _connected;

  // ── GLOBAL CALLBACKS (set once in main.dart) ─────────────────────────────
  static void Function(Map<String, dynamic>)? onBookingAssignedGlobal;
  static void Function(Map<String, dynamic>)? onGoEatDeliveryRequestGlobal;
  static void Function(String orderId)? onGoEatDeliveryAcceptedGlobal;

  // Per-screen optional callbacks
  void Function(String error)? onError;
  void Function(double lat, double lng)? onClientLocation;
  void Function(String bookingId, String status)? onBookingStatusUpdate;
  void Function(Map<String, dynamic> data)? onGoEatOrderAccepted;

  Future<bool> requestLocationPermission() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      return perm != LocationPermission.deniedForever &&
          perm != LocationPermission.denied;
    } catch (_) {
      return false;
    }
  }

  Future<void> connectDashboard(String driverId) async {
    _driverId = driverId;
    if (kDebugMode) {
      debugPrint('🔌 connectDashboard called for driver: $driverId');
    }

    if (_connected && _socket != null) {
      joinDriver(driverId);
      await checkPendingBookings();
      await checkPendingGoEatOrders();
      _startAlwaysOnGps();
      return;
    }

    await _createSocket();
    _startPolling();
    _startAlwaysOnGps();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      checkPendingBookings();
      checkPendingGoEatOrders();
    });
    if (kDebugMode) debugPrint('⏱️ Polling started every 20s');
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _startAlwaysOnGps() {
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _emitDriverLocation();
    });
    if (kDebugMode) debugPrint('📡 Always-on GPS started (5s interval)');
  }

  void _stopAlwaysOnGps() {
    _locationTimer?.cancel();
    _locationTimer = null;
  }

  Future<void> _emitDriverLocation() async {
    if (_socket == null || !_connected || _driverId == null) return;
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      Position pos;
      if (_lastPosition != null &&
          DateTime.now().difference(_lastPosition!.timestamp).inSeconds < 15) {
        pos = _lastPosition!;
      } else {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 4),
        );
        _lastPosition = pos;
      }

      _socket!.emit('driver_location', {
        'driverId': _driverId,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'heading': pos.heading,
        'speed': pos.speed,
      });
    } catch (_) {}
  }

  /// HTTP fallback for GoWash pending bookings (delegates to [MissionRepository]).
  Future<void> checkPendingBookings() async {
    if (_driverId == null || _driverId!.isEmpty) return;
    try {
      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return;

      final snap = await MissionRepository.instance.fetchActiveGoWashMissions();
      for (final offer in snap.pendingOffers) {
        final bookingId = offer['bookingId']?.toString() ?? '';
        if (bookingId.isEmpty) continue;
        if (!_offers.markGoWashShown(bookingId)) continue;

        if (kDebugMode) {
          debugPrint('📦 Found unacknowledged GoWash booking: $bookingId');
        }
        HapticFeedback.heavyImpact();
        onBookingAssignedGlobal?.call(offer);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ checkPendingBookings error: $e');
    }
  }

  /// HTTP fallback for GoEat pending orders (normalized keys + GPS coords).
  Future<void> checkPendingGoEatOrders() async {
    if (_driverId == null || _driverId!.isEmpty) return;
    try {
      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return;

      final offers = await MissionRepository.instance.fetchPendingGoEatOffers();
      for (final offer in offers) {
        final orderId = offer['orderId']?.toString() ?? '';
        if (orderId.isEmpty) continue;
        if (!_offers.markGoEatShown(orderId)) continue;

        if (kDebugMode) {
          debugPrint('🍔 Found unacknowledged GoEat order: $orderId');
        }
        HapticFeedback.heavyImpact();
        onGoEatDeliveryRequestGlobal?.call(offer);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ checkPendingGoEatOrders error: $e');
    }
  }

  Future<void> connect(String bookingId, {String? token}) async {
    _activeBookingId = bookingId;
    if (_connected && _socket != null) {
      _socket!.emit('join_booking', {'bookingId': bookingId, 'role': 'driver'});
      _startRealGps(bookingId);
      return;
    }
    await _createSocket();
  }

  Future<void> _createSocket() async {
    _stopGps();
    _socket?.dispose();
    _socket = null;
    _connected = false;

    final token = await AppStorage.getToken();

    _socket = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setPath('/socket.io/')
          .setAuth({'token': token != null ? 'Bearer $token' : ''})
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(2000)
          .build(),
    );

    _socket!.onConnect((_) {
      _connected = true;
      if (kDebugMode) debugPrint('✅ Socket connected: ${_socket!.id}');
      if (_driverId != null && _driverId!.isNotEmpty) {
        joinDriver(_driverId!);
      }
      if (_activeBookingId != null) {
        _socket!.emit(
          'join_booking',
          {'bookingId': _activeBookingId, 'role': 'driver'},
        );
        _startRealGps(_activeBookingId!);
      }
      checkPendingBookings();
      checkPendingGoEatOrders();
    });

    _socket!.on('booking_assigned', (raw) {
      try {
        final booking = Map<String, dynamic>.from(raw as Map);
        final bookingId = booking['bookingId']?.toString() ?? '';
        if (bookingId.isEmpty) return;
        if (!_offers.markGoWashShown(bookingId)) return;

        final newMission = Mission(
          id: bookingId,
          service: ServiceType.goWash,
          clientName: booking['client_name']?.toString() ?? 'Client',
          clientPhone: booking['client_phone']?.toString() ?? '',
          pickupAddress: 'Pack ${booking['pack_name'] ?? 'Basic'}',
          destinationAddress: 'Sur place · Casablanca',
          scheduledTime: DateTime.now(),
          price: double.tryParse(booking['price']?.toString() ?? '0') ?? 0.0,
          distance: 2.5,
          estimatedMinutes: 5,
          status: MissionStatus.pending,
          currentStep: DeliveryStep.accepted,
        );
        DriverStore.instance.addMission(newMission);

        HapticFeedback.heavyImpact();
        onBookingAssignedGlobal?.call(booking);
      } catch (e) {
        if (kDebugMode) debugPrint('❌ booking_assigned parse error: $e');
      }
    });

    _socket!.on('goeat_delivery_request', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        final orderId = data['orderId']?.toString() ?? '';
        if (orderId.isEmpty) return;
        if (!_offers.markGoEatShown(orderId)) return;

        HapticFeedback.heavyImpact();
        onGoEatDeliveryRequestGlobal?.call(data);
      } catch (e) {
        if (kDebugMode) debugPrint('❌ goeat_delivery_request parse error: $e');
      }
    });

    _socket!.on('goeat_delivery_accepted', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        final orderId = data['orderId']?.toString() ?? '';
        if (orderId.isNotEmpty) {
          onGoEatDeliveryAcceptedGlobal?.call(orderId);
        }
      } catch (_) {}
    });

    _socket!.on('goeat_order_accepted', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        if (kDebugMode) {
          debugPrint(
            '🍳 goeat_order_accepted: orderId=${data["orderId"]} '
            'prepMins=${data["estimatedPrepMinutes"]}',
          );
        }
        onGoEatOrderAccepted?.call(data);
      } catch (e) {
        if (kDebugMode) debugPrint('❌ goeat_order_accepted parse error: $e');
      }
    });

    _socket!.on('client_location', (data) {
      try {
        final lat = (data['lat'] as num).toDouble();
        final lng = (data['lng'] as num).toDouble();
        onClientLocation?.call(lat, lng);
      } catch (_) {}
    });

    _socket!.on('status_update', (data) {
      try {
        final bookingId = data['bookingId']?.toString() ?? '';
        final status = data['status']?.toString() ?? '';
        if (bookingId.isNotEmpty && status.isNotEmpty) {
          onBookingStatusUpdate?.call(bookingId, status);
        }
      } catch (_) {}
    });

    _socket!.onDisconnect((_) {
      _connected = false;
      if (kDebugMode) debugPrint('🔌 Socket disconnected');
    });

    _socket!.onConnectError((e) {
      if (kDebugMode) debugPrint('❌ Socket connect error: $e');
      onError?.call(e.toString());
    });

    _socket!.connect();
  }

  void joinDriver(String driverId) {
    if (_socket == null || !_connected) return;
    _socket!.emit('join_driver', {'driverId': driverId});
    if (kDebugMode) debugPrint('🚗 join_driver emitted: $driverId');
  }

  void sendStatus(String bookingId, String status) {
    if (_socket == null || !_connected) return;
    _socket!.emit('status_update', {'bookingId': bookingId, 'status': status});
  }

  void sendStatusWithData(
    String bookingId,
    String status,
    Map<String, dynamic> extra,
  ) {
    if (_socket == null || !_connected) return;
    _socket!.emit(
      'status_update',
      {'bookingId': bookingId, 'status': status, ...extra},
    );
  }

  void sendDriverLocation(String bookingId, double lat, double lng) {
    _sendPosition(bookingId, lat, lng, 0);
  }

  void endMission() {
    _stopGps();
    _activeBookingId = null;
  }

  bool isBookingShown(String bookingId) => _offers.isGoWashShown(bookingId);
  void acknowledgeBooking(String bookingId) =>
      _offers.markGoWashShown(bookingId);

  bool isGoEatOrderShown(String orderId) => _offers.isGoEatShown(orderId);
  void acknowledgeGoEatOrder(String orderId) =>
      _offers.markGoEatShown(orderId);

  Future<void> _startRealGps(String bookingId) async {
    _stopGps();
    final ok = await requestLocationPermission();
    if (!ok) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      _sendPosition(bookingId, pos.latitude, pos.longitude, pos.heading);
      _positionStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(
        (p) => _sendPosition(bookingId, p.latitude, p.longitude, p.heading),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ GPS error: $e');
    }
  }

  void _sendPosition(
    String bookingId,
    double lat,
    double lng,
    double heading,
  ) {
    if (_socket == null || !_connected) return;
    _socket!.emit(
      'location_update',
      {'bookingId': bookingId, 'lat': lat, 'lng': lng, 'heading': heading},
    );
  }

  void _stopGps() {
    _positionStream?.cancel();
    _positionStream = null;
  }

  void disconnect() {
    stopPolling();
    _stopAlwaysOnGps();
    _stopGps();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _connected = false;
    _activeBookingId = null;
    _driverId = null;
    _lastPosition = null;
    _offers.clearAll();
  }
}
