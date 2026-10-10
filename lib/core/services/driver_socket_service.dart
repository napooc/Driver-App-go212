import 'dart:async';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';

/// GO212 Driver Socket Service — Singleton
/// Dual-layer notification:
///   Layer 1: Socket.IO real-time (booking_assigned event)
///   Layer 2: HTTP polling every 20s (catches missed events, phone-off restarts)
class DriverSocketService {
  DriverSocketService._();
  static final instance = DriverSocketService._();

  IO.Socket? _socket;
  StreamSubscription<Position>? _positionStream;
  Timer? _pollTimer;
  Timer? _locationTimer;   // Always-on GPS → admin live map (5s interval)
  Position? _lastPosition; // Cache last GPS fix for immediate emit on reconnect

  bool _connected = false;
  String? _driverId;
  String? _activeBookingId;

  // Track bookings we've already shown to avoid duplicates
  final Set<String> _shownBookingIds    = {};
  final Set<String> _shownGoEatOrderIds = {};

  bool get isConnected => _connected;


  // ── GLOBAL CALLBACKS ──────────────────────────────────────────────────
  // Set once in main() — fires on ANY screen regardless of navigation state
  static void Function(Map<String, dynamic>)? onBookingAssignedGlobal;
  static void Function(Map<String, dynamic>)? onGoEatDeliveryRequestGlobal;
  static void Function(String orderId)? onGoEatDeliveryAcceptedGlobal;

  // Per-screen optional callbacks
  void Function(String error)? onError;
  void Function(double lat, double lng)? onClientLocation;
  void Function(String bookingId, String status)? onBookingStatusUpdate;
  /// Fires when vendor accepts a GoEat order with estimated prep time.
  /// Payload: { orderId, estimatedPrepMinutes, prepAcceptedAt, ... }
  void Function(Map<String, dynamic> data)? onGoEatOrderAccepted;

  // ── LOCATION PERMISSION ───────────────────────────────────────────────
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

  // ── CONNECT DASHBOARD (called right after login) ───────────────────────
  Future<void> connectDashboard(String driverId) async {
    _driverId = driverId;
    if (kDebugMode) debugPrint('🔌 connectDashboard called for driver: $driverId');

    if (_connected && _socket != null) {
      // Already connected — re-join driver room to be safe
      joinDriver(driverId);
      // Also immediately check for any pending bookings
      await checkPendingBookings();
      await checkPendingGoEatOrders(); // Check for admin-assigned GoEat orders
      // Start always-on GPS if not already running
      _startAlwaysOnGps();
      return;
    }

    await _createSocket();
    // Start HTTP polling as backup (catches missed events + phone-off restarts)
    _startPolling();
    // Start always-on GPS broadcast to admin live map
    _startAlwaysOnGps();
  }

  // ── START HTTP POLLING ────────────────────────────────────────────────
  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      checkPendingBookings();
      checkPendingGoEatOrders(); // Also poll GoEat assignments from admin
    });
    if (kDebugMode) debugPrint('⏱️ Polling started every 20s');
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  // ── ALWAYS-ON GPS → ADMIN LIVE MAP ──────────────────────────────────────
  // Sends driver_location every 5s regardless of booking state
  // This is what powers the "📡 Livreurs Live" admin dashboard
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
          permission == LocationPermission.deniedForever) return;

      // Use last cached position if within 15s (avoid hammering GPS hardware)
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
        'lat':     pos.latitude,
        'lng':     pos.longitude,
        'heading': pos.heading,
        'speed':   pos.speed,
      });
    } catch (_) {
      // Silently ignore GPS errors — driver may have location off temporarily
    }
  }

  // ── HTTP: FETCH PENDING BOOKINGS (the key fallback mechanism) ─────────
  // Runs on: startup, app resume, every 20s
  // Shows modal if there's an unacknowledged active booking
  Future<void> checkPendingBookings() async {
    if (_driverId == null || _driverId!.isEmpty) return;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) return;

      final response = await http
          .get(
            Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/driver/bookings/active'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final bookings = (body['data'] as List?) ?? [];

        for (final booking in bookings) {
          final bookingId = booking['id']?.toString() ?? '';
          final status = booking['status']?.toString() ?? '';

          if (bookingId.isEmpty) continue;
          // Already shown this booking — skip
          if (_shownBookingIds.contains(bookingId)) continue;
          // Only show for fresh assignments
          if (!['pending', 'accepted'].contains(status)) continue;

          if (kDebugMode) {
            debugPrint('📦 Found unacknowledged booking: $bookingId ($status)');
          }

          _shownBookingIds.add(bookingId);

          // Normalize HTTP response fields to match socket event format
          final data = <String, dynamic>{
            'bookingId': bookingId,
            'pack_name': booking['pack_name'],
            'vehicle_type': booking['vehicle_type'],
            'brand_name': booking['brand_name'],
            'price': booking['price'],
            'client_name': booking['client_name'],
            'client_phone': booking['client_phone'],
            'selected_date': booking['selected_date'],
            'selected_time': booking['selected_time'],
          };

          HapticFeedback.heavyImpact();
          onBookingAssignedGlobal?.call(data);
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ checkPendingBookings error: $e');
    }
  }

  // ── HTTP: FETCH PENDING GOEAT ORDERS (fallback for admin-assigned orders) ─
  // Runs on: startup, app resume, every 20s polling
  // Shows GoEat delivery request modal if driver has unacknowledged pending orders
  Future<void> checkPendingGoEatOrders() async {
    if (_driverId == null || _driverId!.isEmpty) return;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) return;

      final response = await http
          .get(
            Uri.parse('${AppConfig.baseUrl}/api/goeat/driver/pending-orders'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final orders = (body['data'] as List?) ?? [];

        for (final order in orders) {
          final orderId = order['id']?.toString() ?? order['orderId']?.toString() ?? '';
          if (orderId.isEmpty) continue;
          // Already shown — skip to prevent duplicate modals
          if (_shownGoEatOrderIds.contains(orderId)) continue;

          if (kDebugMode) {
            debugPrint('🍔 Found unacknowledged GoEat order: $orderId');
          }

          _shownGoEatOrderIds.add(orderId);

          final data = <String, dynamic>{
            'orderId': orderId,
            'restaurantName': order['restaurant_name'],
            'restaurantAddress': order['restaurant_address'],
            'clientAddress': order['delivery_address'],
            'clientName': order['client_name'],
            'clientPhone': order['client_phone'],
            'totalPrice': order['total_price'],
            'items': order['items'],
          };

          HapticFeedback.heavyImpact();
          onGoEatDeliveryRequestGlobal?.call(data);
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('❌ checkPendingGoEatOrders error: $e');
    }
  }

  // ── CONNECT BOOKING ROOM ──────────────────────────────────────────────
  Future<void> connect(String bookingId, {String? token}) async {
    _activeBookingId = bookingId;
    if (_connected && _socket != null) {
      _socket!.emit('join_booking', {'bookingId': bookingId, 'role': 'driver'});
      _startRealGps(bookingId);
      return;
    }
    await _createSocket();
  }

  // ── CREATE SOCKET ─────────────────────────────────────────────────────
  Future<void> _createSocket() async {
    _stopGps();
    _socket?.dispose();
    _socket = null;
    _connected = false;

    final storage = AppStorage.instance;
    final token = await storage.read(key: 'access_token');

    _socket = IO.io(
      AppConfig.socketUrl,
      IO.OptionBuilder()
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
            'join_booking', {'bookingId': _activeBookingId, 'role': 'driver'});
        _startRealGps(_activeBookingId!);
      }
      // On reconnect, check for any missed bookings (GoWash + GoEat)
      checkPendingBookings();
      checkPendingGoEatOrders();
    });

    // ── BOOKING ASSIGNED (socket real-time, Layer 1) ──────────────────
    _socket!.on('booking_assigned', (raw) {
      try {
        final booking = Map<String, dynamic>.from(raw as Map);
        final bookingId = booking['bookingId']?.toString() ?? '';
        if (bookingId.isEmpty) return;

        if (kDebugMode) {
          debugPrint('🔔 booking_assigned received: $bookingId');
        }

        // Skip if already shown via HTTP poll
        if (_shownBookingIds.contains(bookingId)) return;
        _shownBookingIds.add(bookingId);

        // Instantly add to store so UI updates with 0s delay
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

    // ── GoEat delivery request (broadcast to all drivers) ─────────────
    _socket!.on('goeat_delivery_request', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        final orderId = data['orderId']?.toString() ?? '';
        if (orderId.isEmpty) return;
        if (_shownGoEatOrderIds.contains(orderId)) return;
        _shownGoEatOrderIds.add(orderId);
        HapticFeedback.heavyImpact();
        onGoEatDeliveryRequestGlobal?.call(data);
      } catch (e) {
        if (kDebugMode) debugPrint('❌ goeat_delivery_request parse error: $e');
      }
    });

    // ── GoEat delivery accepted by another driver → dismiss offer ─────
    _socket!.on('goeat_delivery_accepted', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        final orderId = data['orderId']?.toString() ?? '';
        if (orderId.isNotEmpty) {
          onGoEatDeliveryAcceptedGlobal?.call(orderId);
        }
      } catch (_) {}
    });

    // ── GoEat order accepted with prep time (vendor set ETA) ─────────
    _socket!.on('goeat_order_accepted', (raw) {
      try {
        final data = Map<String, dynamic>.from(raw as Map);
        if (kDebugMode) {
          debugPrint('🍳 goeat_order_accepted: orderId=${data["orderId"]} prepMins=${data["estimatedPrepMinutes"]}');
        }
        onGoEatOrderAccepted?.call(data);
      } catch (e) {
        if (kDebugMode) debugPrint('❌ goeat_order_accepted parse error: $e');
      }
    });

    // ── Client GPS ────────────────────────────────────────────────────
    _socket!.on('client_location', (data) {
      try {
        final lat = (data['lat'] as num).toDouble();
        final lng = (data['lng'] as num).toDouble();
        onClientLocation?.call(lat, lng);
      } catch (_) {}
    });

    // ── Status sync ───────────────────────────────────────────────────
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
      String bookingId, String status, Map<String, dynamic> extra) {
    if (_socket == null || !_connected) return;
    _socket!.emit(
        'status_update', {'bookingId': bookingId, 'status': status, ...extra});
  }

  void sendDriverLocation(String bookingId, double lat, double lng) {
    _sendPosition(bookingId, lat, lng, 0);
  }

  void endMission() {
    _stopGps();
    _activeBookingId = null;
  }

  /// Call when the driver explicitly accepts a GoWash booking
  void acknowledgeBooking(String bookingId) {
    _shownBookingIds.add(bookingId);
  }

  /// Call when the driver explicitly accepts/rejects a GoEat order
  void acknowledgeGoEatOrder(String orderId) {
    _shownGoEatOrderIds.add(orderId);
  }

  /// Returns true if this GoEat order was already displayed to the driver.
  /// Used by the FCM handler to avoid showing a duplicate modal when the
  /// socket path already triggered the accept/reject dialog.
  bool isGoEatOrderShown(String orderId) => _shownGoEatOrderIds.contains(orderId);

  Future<void> _startRealGps(String bookingId) async {
    _stopGps();
    final ok = await requestLocationPermission();
    if (!ok) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      _sendPosition(bookingId, pos.latitude, pos.longitude, pos.heading);
      _positionStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, distanceFilter: 5),
      ).listen(
          (p) => _sendPosition(bookingId, p.latitude, p.longitude, p.heading));
    } catch (e) {
      if (kDebugMode) debugPrint('❌ GPS error: $e');
    }
  }

  void _sendPosition(
      String bookingId, double lat, double lng, double heading) {
    if (_socket == null || !_connected) return;
    _socket!.emit('location_update',
        {'bookingId': bookingId, 'lat': lat, 'lng': lng, 'heading': heading});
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
    _shownBookingIds.clear();
    _shownGoEatOrderIds.clear();
  }
}
