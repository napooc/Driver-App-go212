import 'dart:async';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/mission_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// GO212 Driver Socket Service — Singleton.
///
/// Responsibilities:
/// - Real-time Socket.IO transport (booking_assigned, goeat_delivery_request, etc.)
/// - HTTP polling fallback every 20s via [MissionRepository] while on duty.
/// - Forwarding positions emitted by [DriverLocationTracker] (owns ZERO GPS streams).
class DriverSocketService {
  DriverSocketService._();
  static final instance = DriverSocketService._();

  io.Socket? _socket;
  Timer? _pollTimer;
  Timer? _heartbeatTimer;

  bool _connected = false;
  bool _creatingSocket = false;
  bool _refreshingSocketAuth = false;
  bool _inForeground = true;
  DriverGpsAvailability _gpsAvailability = DriverGpsAvailability.unavailable;
  String? _driverId;
  String? _presenceSessionId;
  String? _activeBookingId;

  void setPresenceSessionId(String? sessionId) {
    _presenceSessionId = sessionId;
  }

  MissionOfferCoordinator get _offers => MissionOfferCoordinator.instance;

  bool get isConnected => _connected;

  void setAppInForeground(bool inForeground) {
    _inForeground = inForeground;
    if (inForeground && _connected && DriverStore.instance.isOnline) {
      _startHeartbeat();
      emitHeartbeat();
    } else if (!inForeground) {
      _stopHeartbeat();
    }
  }

  void updateGpsAvailability(DriverGpsAvailability availability) {
    if (_gpsAvailability == availability) return;
    _gpsAvailability = availability;
    if (_connected && _inForeground && DriverStore.instance.isOnline) {
      emitHeartbeat();
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_inForeground || !DriverStore.instance.isOnline || !_connected) return;
      emitHeartbeat();
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void emitHeartbeat() {
    if (_socket == null ||
        !_connected ||
        _driverId == null ||
        _driverId!.isEmpty ||
        !DriverStore.instance.isOnline) {
      return;
    }
    _socket!.emitWithAck(
      'driver_heartbeat',
      {
        'driverId': _driverId,
        'dutyStatus': 'on_duty',
        'gpsStatus': _gpsAvailability.wireValue,
        'lifecycle': _inForeground ? 'foreground' : 'background',
        if (_presenceSessionId != null && _presenceSessionId!.isNotEmpty)
          'presenceSessionId': _presenceSessionId,
      },
      ack: (dynamic response) {
        if (response is Map) {
          final ok = response['ok'] == true;
          final code = response['code']?.toString() ?? '';
          onHeartbeatResult?.call(
            ok: ok,
            unauthorized: code == 'FORBIDDEN' || code == 'UNAUTHORIZED',
            revoked: code == 'SESSION_REVOKED' || code == 'SESSION_MISMATCH',
            presenceSessionId: response['presenceSessionId']?.toString(),
            unstableAt: DateTime.tryParse(response['unstableAt']?.toString() ?? ''),
            leaseExpiresAt:
                DateTime.tryParse(response['leaseExpiresAt']?.toString() ?? ''),
          );
        }
      },
    );
  }

  /// Best-effort immediate offline notification (socket + HTTP) for explicit
  /// off-duty, logout, or app closure. Never hangs when disconnected.
  Future<void> notifyExplicitOffline({required String reason}) async {
    final driverId = _driverId ?? DriverStore.instance.driverId;
    final sid = _presenceSessionId;
    if (_socket != null && _connected && driverId != null && driverId.isNotEmpty) {
      try {
        _socket!.emit('driver_offline', {
          'driverId': driverId,
          'reason': reason,
          if (sid != null && sid.isNotEmpty) 'presenceSessionId': sid,
        });
      } catch (_) {}
    }

    try {
      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return;
      await DriverApiClient.instance.post(
        '/api/v1/drivers/presence/offline',
        body: {
          'reason': reason,
          if (sid != null && sid.isNotEmpty) 'presenceSessionId': sid,
        },
        timeout: const Duration(seconds: 3),
      );
    } catch (_) {}
  }

  // ── GLOBAL CALLBACKS (set once in main.dart) ─────────────────────────────
  static void Function(Map<String, dynamic>)? onBookingAssignedGlobal;
  static void Function(Map<String, dynamic>)? onGoEatDeliveryRequestGlobal;
  static void Function(String orderId)? onGoEatDeliveryAcceptedGlobal;

  // Per-screen optional callbacks
  void Function(String error)? onError;
  void Function(bool connected)? onSocketStateChanged;
  void Function({
    required bool ok,
    bool unauthorized,
    bool revoked,
    String? presenceSessionId,
    DateTime? unstableAt,
    DateTime? leaseExpiresAt,
  })? onHeartbeatResult;
  void Function(double lat, double lng)? onClientLocation;
  void Function(String bookingId, String status)? onBookingStatusUpdate;
  void Function(Map<String, dynamic> data)? onGoEatOrderAccepted;

  Future<void> connectDashboard(String driverId) async {
    _driverId = driverId;
    if (!DriverStore.instance.isOnline) {
      disconnect();
      return;
    }
    if (kDebugMode) {
      debugPrint('🔌 connectDashboard called for driver: $driverId');
    }

    if (_connected && _socket != null) {
      joinDriver(driverId);
      await checkPendingBookings();
      await checkPendingGoEatOrders();
      return;
    }

    await _createSocket();
    if (_driverId != null && DriverStore.instance.isOnline) {
      _startPolling();
    }
  }

  /// Ensures socket auth and connection remain live after resume / reconnect.
  Future<void> ensureConnected() async {
    if (!DriverStore.instance.isOnline ||
        _driverId == null ||
        _driverId!.isEmpty) {
      return;
    }

    if (_connected && _socket != null) {
      await checkPendingBookings();
      await checkPendingGoEatOrders();
      return;
    }

    final token = await AppStorage.getToken();
    if (token == null || token.isEmpty) return;

    final claims = JwtDecoder.parseClaims(token);
    if (claims != null && claims.isExpiredAt(DateTime.now())) {
      final refreshed = await DriverApiClient.instance.refreshSession();
      if (!refreshed) return;
    }

    if (!DriverStore.instance.isOnline ||
        _driverId == null ||
        _driverId!.isEmpty) {
      return;
    }

    await _createSocket();
    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!DriverStore.instance.isOnline || _driverId == null) return;
      checkPendingBookings();
      checkPendingGoEatOrders();
    });
    if (kDebugMode) debugPrint('⏱️ Polling started every 20s');
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// HTTP fallback for GoWash pending bookings (delegates to [MissionRepository]).
  Future<void> checkPendingBookings() async {
    if (!DriverStore.instance.isOnline ||
        _driverId == null ||
        _driverId!.isEmpty) {
      return;
    }
    try {
      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return;

      final snap = await MissionRepository.instance.fetchActiveGoWashMissions();
      if (!DriverStore.instance.isOnline || _driverId == null) return;

      for (final offer in snap.pendingOffers) {
        final bookingId = offer['bookingId']?.toString() ?? '';
        if (bookingId.isEmpty) continue;
        if (_offers.isGoWashAccepted(bookingId)) continue;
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
    if (!DriverStore.instance.isOnline ||
        _driverId == null ||
        _driverId!.isEmpty) {
      return;
    }
    try {
      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return;

      final offers = await MissionRepository.instance.fetchPendingGoEatOffers();
      if (!DriverStore.instance.isOnline || _driverId == null) return;

      for (final offer in offers) {
        final orderId = offer['orderId']?.toString() ?? '';
        if (orderId.isEmpty) continue;
        if (_offers.isGoEatAccepted(orderId)) continue;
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
    if (!DriverStore.instance.isOnline) return;
    if (_connected && _socket != null) {
      _socket!.emit('join_booking', {'bookingId': bookingId, 'role': 'driver'});
      return;
    }
    await _createSocket();
  }

  Future<void> _createSocket() async {
    if (_creatingSocket || !DriverStore.instance.isOnline) return;
    _creatingSocket = true;
    try {
      _socket?.dispose();
      _socket = null;
      _connected = false;

      final token = await AppStorage.getToken();
      if (token == null ||
          token.isEmpty ||
          !DriverStore.instance.isOnline ||
          _driverId == null) {
        return;
      }

      _socket = io.io(
        AppConfig.socketUrl,
        io.OptionBuilder()
            .setTransports(['websocket', 'polling'])
            .setPath('/socket.io/')
            .setAuth({'token': 'Bearer $token'})
            .enableAutoConnect()
            .enableReconnection()
            .setReconnectionAttempts(999)
            .setReconnectionDelay(2000)
            .build(),
      );

      _socket!.onConnect((_) {
        if (!DriverStore.instance.isOnline ||
            _driverId == null ||
            _driverId!.isEmpty) {
          disconnect();
          return;
        }
        _connected = true;
        if (kDebugMode) debugPrint('✅ Socket connected: ${_socket?.id}');
        onSocketStateChanged?.call(true);
        joinDriver(_driverId!);
        emitHeartbeat();
        if (_inForeground) {
          _startHeartbeat();
        }
        if (_activeBookingId != null) {
          _socket?.emit(
            'join_booking',
            {'bookingId': _activeBookingId, 'role': 'driver'},
          );
        }
        checkPendingBookings();
        checkPendingGoEatOrders();
      });

      _socket!.on('booking_assigned', (raw) {
        if (!DriverStore.instance.isOnline || _driverId == null) return;
        try {
          final booking = Map<String, dynamic>.from(raw as Map);
          final bookingId = booking['bookingId']?.toString() ?? '';
          if (bookingId.isEmpty) return;
          if (_offers.isGoWashAccepted(bookingId)) return;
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
        if (!DriverStore.instance.isOnline || _driverId == null) return;
        try {
          final data = Map<String, dynamic>.from(raw as Map);
          final orderId = data['orderId']?.toString() ?? '';
          if (orderId.isEmpty) return;
          if (_offers.isGoEatAccepted(orderId)) return;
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
        _stopHeartbeat();
        onSocketStateChanged?.call(false);
        if (kDebugMode) debugPrint('🔌 Socket disconnected');
      });

      _socket!.onConnectError((e) {
        final msg = e.toString();
        if (kDebugMode) debugPrint('❌ Socket connect error: $msg');
        onError?.call(msg);
        if (msg.toLowerCase().contains('token') && !_refreshingSocketAuth) {
          _refreshingSocketAuth = true;
          unawaited(
            DriverApiClient.instance.refreshSession().then((refreshed) async {
              if (refreshed &&
                  DriverStore.instance.isOnline &&
                  _driverId != null &&
                  _driverId!.isNotEmpty) {
                await _createSocket();
              }
            }).whenComplete(() {
              _refreshingSocketAuth = false;
            }),
          );
        }
      });

      _socket!.connect();
    } finally {
      _creatingSocket = false;
    }
  }

  /// Emits fleet-wide live location received from [DriverLocationTracker].
  /// Never buffers or replays stale positions while disconnected.
  void emitDriverLocation({
    required double lat,
    required double lng,
    required double heading,
    required double speed,
    required DateTime timestamp,
  }) {
    if (_socket == null ||
        !_connected ||
        !_socket!.connected ||
        _driverId == null ||
        !DriverStore.instance.isOnline) {
      return;
    }
    final age = DateTime.now().toUtc().difference(timestamp.toUtc());
    if (age > const Duration(seconds: 60)) return;

    _socket!.emit('driver_location', {
      'driverId': _driverId,
      'lat': lat,
      'lng': lng,
      'heading': heading,
      'speed': speed,
      'timestamp': timestamp.toUtc().toIso8601String(),
      if (_presenceSessionId != null && _presenceSessionId!.isNotEmpty)
        'presenceSessionId': _presenceSessionId,
    });
  }

  /// Emits mission-room location received from [DriverLocationTracker].
  void emitMissionLocation({
    required String bookingId,
    required double lat,
    required double lng,
    required double heading,
  }) {
    if (_socket == null || !_connected || _activeBookingId != bookingId) return;
    _socket!.emit(
      'location_update',
      {'bookingId': bookingId, 'lat': lat, 'lng': lng, 'heading': heading},
    );
  }

  void joinDriver(String driverId) {
    if (_socket == null || !_connected) return;
    _socket!.emit('join_driver', {
      'driverId': driverId,
      'gpsStatus': _gpsAvailability.wireValue,
    });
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

  void endMission() {
    _activeBookingId = null;
  }

  bool isBookingShown(String bookingId) => _offers.isGoWashShown(bookingId);
  void acknowledgeBooking(String bookingId) =>
      _offers.markGoWashShown(bookingId);

  bool isGoEatOrderShown(String orderId) => _offers.isGoEatShown(orderId);
  void acknowledgeGoEatOrder(String orderId) =>
      _offers.markGoEatShown(orderId);

  void disconnect() {
    _stopHeartbeat();
    stopPolling();
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _connected = false;
    _creatingSocket = false;
    _refreshingSocketAuth = false;
    _activeBookingId = null;
    _driverId = null;
    _offers.clearAll();
  }
}
