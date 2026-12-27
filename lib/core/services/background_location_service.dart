// lib/core/services/background_location_service.dart
//
// GO212 Driver — Unified Location-Only Foreground Service & WorkManager Layer
//
// Architecture:
//   1. Foreground (app open)   -> DriverLocationTracker owns single GPS stream
//                                 (this background isolate skips polling while
//                                 appInForeground == true -> zero duplicates).
//   2. Background (minimized)  -> Android location-only FGS posts HTTP GPS fix
//                                 every 10s when on duty & authenticated.
//   3. Killed app              -> WorkManager 15-min periodic fallback checks
//                                 duty + auth before GPS fix & GoWash/GoEat poll.
//
// Android 14+/15+ Play policy compliance:
//   - foregroundServiceTypes: [AndroidForegroundType.location] ONLY (no dataSync).
//   - autoStart: false, autoStartOnBoot: false.
//   - OS-level FCM push handles background offer delivery (no background Socket.IO).

import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/domain/location_freshness.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:workmanager/workmanager.dart';

const String _kPeriodicWorkUniqueName = 'go212-driver-bg-sync';

/// Legacy pre-D1 WorkManager unique task names cancelled during upgrade initialization.
const List<String> kLegacyPeriodicWorkUniqueNames = [
  'go212-booking-check',
  'go212_driver_location',
];
const String _kNotifChannelId = 'go212_tracking';
const String _kNotifChannelName = 'GO212 — Suivi actif';
const int _kNotifId = 888;

const List<String> _kOfferTimeKeys = [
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

void _copyOfferTimeKeys(Map source, Map<String, dynamic> target) {
  for (final key in _kOfferTimeKeys) {
    if (source.containsKey(key) && source[key] != null) {
      target[key] = source[key];
    }
  }
}

Future<({String token, String driverId, String sessionId})?> _readActiveDriverAuth() async {
  final duty = await AppStorage.instance.read(key: AppStorage.keyDutyOnline);
  if (duty != 'true') return null;

  final sid = await AppStorage.instance.read(key: AppStorage.keyPresenceSessionId);
  if (sid == null || sid.isEmpty) return null;

  final token = await AppStorage.getToken();
  if (token == null || token.isEmpty) return null;

  final claims = JwtDecoder.parseClaims(token);
  if (claims == null || claims.subject.isEmpty || claims.role != 'driver') {
    return null;
  }
  return (token: token, driverId: claims.subject, sessionId: sid);
}

Future<({String? token, bool unauthorized})> _refreshAccessTokenInIsolate() async {
  try {
    final refresh = await AppStorage.getRefresh();
    if (refresh == null || refresh.isEmpty) {
      return (token: null, unauthorized: true);
    }

    final res = await http
        .post(
          Uri.parse('${AppConfig.baseUrl}/api/v1/auth/refresh'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh_token': refresh}),
        )
        .timeout(const Duration(seconds: 6));

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      final data = decoded is Map ? decoded['data'] : null;
      final newAccess = data is Map ? data['access_token']?.toString() : null;
      final newRefresh = data is Map ? data['refresh_token']?.toString() : null;
      if (newAccess != null && newAccess.isNotEmpty) {
        await AppStorage.saveTokens(
          accessToken: newAccess,
          refreshToken:
              (newRefresh != null && newRefresh.isNotEmpty) ? newRefresh : null,
        );
        return (token: newAccess, unauthorized: false);
      }
      return (token: null, unauthorized: false);
    }

    if (res.statusCode == 401 || res.statusCode == 403) {
      await AppStorage.clearTokens();
      return (token: null, unauthorized: true);
    }

    return (token: null, unauthorized: false);
  } catch (_) {
    return (token: null, unauthorized: false);
  }
}

/// Sends a lightweight authenticated HTTP presence heartbeat from the background
/// FGS isolate when GPS is disabled, denied, or temporarily unavailable.
/// Returns `true` if the isolate should stop itself (refresh explicitly rejected).
Future<bool> _sendPresenceHeartbeatWithRefresh(
  String initialToken, {
  required String gpsStatus,
  required String source,
}) async {
  Future<http.Response> postBeat(String token, String sessionId) => http
      .post(
        Uri.parse('${AppConfig.baseUrl}/api/v1/drivers/presence/heartbeat'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'gpsStatus': gpsStatus,
          'dutyStatus': 'on_duty',
          'source': source,
          'presenceSessionId': sessionId,
        }),
      )
      .timeout(const Duration(seconds: 4));

  try {
    final recheck = await _readActiveDriverAuth();
    if (recheck == null) return true;
    var res = await postBeat(initialToken, recheck.sessionId);
    if (res.statusCode == 409 || res.statusCode == 404) return true;
    if (res.statusCode == 401) {
      final refreshed = await _refreshAccessTokenInIsolate();
      if (refreshed.unauthorized) return true;
      if (refreshed.token != null && refreshed.token!.isNotEmpty) {
        res = await postBeat(refreshed.token!, recheck.sessionId);
        if (res.statusCode == 401 ||
            res.statusCode == 403 ||
            res.statusCode == 409 ||
            res.statusCode == 404) {
          return true;
        }
      }
    }
    return false;
  } catch (_) {
    return false;
  }
}

/// Returns `true` if the isolate should stop itself (refresh explicitly rejected).
Future<bool> _sendLocationWithRefresh(String initialToken) async {
  try {
    final preAuth = await _readActiveDriverAuth();
    if (preAuth == null) return true;

    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      return await _sendPresenceHeartbeatWithRefresh(
        preAuth.token,
        gpsStatus: DriverGpsAvailability.disabled.wireValue,
        source: 'http_background_heartbeat',
      );
    }

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return await _sendPresenceHeartbeatWithRefresh(
        preAuth.token,
        gpsStatus: DriverGpsAvailability.permissionDenied.wireValue,
        source: 'http_background_heartbeat',
      );
    }

    Position pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return await _sendPresenceHeartbeatWithRefresh(
        preAuth.token,
        gpsStatus: DriverGpsAvailability.unavailable.wireValue,
        source: 'http_background_heartbeat',
      );
    }

    // Re-check duty & auth AFTER acquiring fix so off-duty/logout never leaks a fix.
    final postAuth = await _readActiveDriverAuth();
    if (postAuth == null) return true;

    final validator = LocationFreshnessValidator();
    final check = validator.validate(
      lat: pos.latitude,
      lng: pos.longitude,
      timestamp: pos.timestamp,
      now: DateTime.now().toUtc(),
    );
    if (!check.accepted) {
      return await _sendPresenceHeartbeatWithRefresh(
        postAuth.token,
        gpsStatus: check.reason == 'stale_timestamp'
            ? 'stale'
            : DriverGpsAvailability.unavailable.wireValue,
        source: 'http_background_heartbeat',
      );
    }

    Future<http.Response> postFix(String token) => http
        .post(
          Uri.parse('${AppConfig.baseUrl}/api/v1/drivers/location'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'lat': pos.latitude,
            'lng': pos.longitude,
            'heading': pos.heading,
            'speed': pos.speed,
            'recordedAt': pos.timestamp.toUtc().toIso8601String(),
            'presenceSessionId': postAuth.sessionId,
          }),
        )
        .timeout(const Duration(seconds: 4));

    var res = await postFix(postAuth.token);
    if (res.statusCode == 409) return true;
    if (res.statusCode == 401) {
      final refreshed = await _refreshAccessTokenInIsolate();
      if (refreshed.unauthorized) return true;
      if (refreshed.token != null && refreshed.token!.isNotEmpty) {
        res = await postFix(refreshed.token!);
        if (res.statusCode == 401 ||
            res.statusCode == 403 ||
            res.statusCode == 409) {
          return true;
        }
      }
    }
    return false;
  } catch (_) {
    return false;
  }
}

Future<http.Response?> _getWithIsolateRefresh(
  String url,
  String initialToken,
) async {
  Future<http.Response> doGet(String token) => http
      .get(
        Uri.parse(url),
        headers: {'Authorization': 'Bearer $token'},
      )
      .timeout(const Duration(seconds: 10));

  try {
    var res = await doGet(initialToken);
    if (res.statusCode == 401) {
      final refreshed = await _refreshAccessTokenInIsolate();
      if (refreshed.token != null && refreshed.token!.isNotEmpty) {
        res = await doGet(refreshed.token!);
      }
    }
    return res;
  } catch (_) {
    return null;
  }
}

Future<void> _ensureTrackingChannel(
  FlutterLocalNotificationsPlugin plugin,
) async {
  const androidChannel = AndroidNotificationChannel(
    _kNotifChannelId,
    _kNotifChannelName,
    description: 'GO212 envoie votre position au serveur pendant votre service',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
    showBadge: false,
  );
  await plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(androidChannel);
}

// ─── Foreground Service Isolate Entry Point ─────────────────────────────────
@pragma('vm:entry-point')
void backgroundServiceEntryPoint(ServiceInstance service) {
  Timer? timer;
  var appInForeground = true;
  var stopped = false;

  void stopSelf() {
    if (stopped) return;
    stopped = true;
    timer?.cancel();
    timer = null;
    service.stopSelf();
  }

  // Register stopService FIRST so logout/off-duty always terminates cleanly.
  service.on('stopService').listen((_) => stopSelf());

  service.on('appLifecycle').listen((event) {
    if (event != null && event.containsKey('foreground')) {
      appInForeground = event['foreground'] == true;
    }
  });

  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((_) {
      service.setAsForegroundService();
    });
    service.on('setAsBackground').listen((_) {
      service.setAsBackgroundService();
    });
  }

  timer = Timer.periodic(const Duration(seconds: 5), (_) async {
    if (stopped) return;
    final auth = await _readActiveDriverAuth();
    if (auth == null) {
      stopSelf();
      return;
    }

    // Foreground GPS is owned exclusively by DriverLocationTracker (no duplicate stream/POST).
    if (appInForeground) return;

    final shouldStop = await _sendLocationWithRefresh(auth.token);
    if (shouldStop) {
      stopSelf();
      return;
    }

    service.invoke('location_tick', {'ts': DateTime.now().toUtc().toIso8601String()});
  });
}

// ─── WorkManager Periodic Fallback (Killed App) ─────────────────────────────
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      final auth = await _readActiveDriverAuth();
      if (auth == null) return true;

      final shouldStop = await _sendLocationWithRefresh(auth.token);
      if (shouldStop) return true;

      const androidSettings = AndroidInitializationSettings('ic_notification');
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(android: androidSettings),
      );

      final shownRaw =
          await AppStorage.instance.read(key: AppStorage.keyShownBookingIds) ??
              '';
      final shownList =
          shownRaw.split(',').where((id) => id.isNotEmpty).toList();
      final shownIds = shownList.toSet();
      var dirty = false;

      // 1. Poll GoWash pending offers
      final goWashRes = await _getWithIsolateRefresh(
        '${AppConfig.baseUrl}/api/v1/gowash/driver/bookings/active',
        auth.token,
      );
      if (goWashRes != null && goWashRes.statusCode == 200) {
        final body = jsonDecode(goWashRes.body);
        final rows = (body is Map && body['data'] is List)
            ? body['data'] as List
            : const [];

        for (final raw in rows) {
          if (raw is! Map) continue;
          final bookingId = raw['id']?.toString() ?? '';
          final status = raw['status']?.toString() ?? '';
          if (bookingId.isEmpty) continue;
          final dedupKey = 'gw:$bookingId';
          if (shownIds.contains(dedupKey) || shownIds.contains(bookingId)) {
            continue;
          }
          if (!const ['pending', 'accepted', 'assigning'].contains(status)) {
            continue;
          }

          final pack = raw['pack_name']?.toString() ?? 'GoWash';
          final price =
              double.tryParse(raw['price']?.toString() ?? '0')?.toStringAsFixed(0) ??
                  '0';
          final veh = raw['vehicle_type']?.toString() ?? 'Véhicule';

          final payloadMap = <String, dynamic>{
            'type': 'booking_assigned',
            'driverId': auth.driverId,
            'bookingId': bookingId,
            'pack_name': raw['pack_name'],
            'vehicle_type': raw['vehicle_type'],
            'brand_name': raw['brand_name'],
            'price': raw['price'],
            'client_name': raw['client_name'],
            'client_phone': raw['client_phone'],
            'selected_date': raw['selected_date'],
            'selected_time': raw['selected_time'],
          };
          _copyOfferTimeKeys(raw, payloadMap);

          await plugin.show(
            id: dedupKey.hashCode,
            title: 'GO212 — Nouvelle commande $price DH',
            body: 'Pack $pack · $veh · Ouvrez l\'app pour confirmer',
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                'go212_bookings',
                'Commandes GO212',
                channelDescription: 'Nouvelles commandes assignées',
                icon: 'ic_notification',
                largeIcon: DrawableResourceAndroidBitmap('go212_splash'),
                color: Color(0xFF007832),
                importance: Importance.max,
                priority: Priority.high,
                fullScreenIntent: true,
                playSound: true,
                enableVibration: true,
              ),
            ),
            payload: jsonEncode(payloadMap),
          );

          shownIds.add(dedupKey);
          shownList.add(dedupKey);
          dirty = true;
        }
      }

      // 2. Poll GoEat pending orders
      final goEatRes = await _getWithIsolateRefresh(
        '${AppConfig.baseUrl}/api/goeat/driver/pending-orders',
        auth.token,
      );
      if (goEatRes != null && goEatRes.statusCode == 200) {
        final body = jsonDecode(goEatRes.body);
        final rows = (body is Map && body['data'] is List)
            ? body['data'] as List
            : const [];

        for (final raw in rows) {
          if (raw is! Map) continue;
          final orderId =
              raw['id']?.toString() ?? raw['orderId']?.toString() ?? '';
          if (orderId.isEmpty) continue;
          final dedupKey = 'ge:$orderId';
          if (shownIds.contains(dedupKey) || shownIds.contains(orderId)) {
            continue;
          }

          final restName =
              raw['restaurant_name']?.toString() ??
              raw['restaurantName']?.toString() ??
              'Restaurant';
          final delivAddr =
              raw['delivery_address']?.toString() ??
              raw['deliveryAddress']?.toString() ??
              'Livraison';
          final total =
              (raw['total_price'] ?? raw['total'] ?? raw['delivery_fee'] ?? '0')
                  .toString();

          final payloadMap = <String, dynamic>{
            'type': 'goeat_delivery_request',
            'driverId': auth.driverId,
            'orderId': orderId,
            'restaurantName': restName,
            'restaurantAddress':
                raw['restaurant_address'] ?? raw['restaurantAddress'],
            'deliveryAddress': delivAddr,
            'restaurantLat': raw['restaurant_lat'] ?? raw['restaurantLat'],
            'restaurantLng': raw['restaurant_lng'] ?? raw['restaurantLng'],
            'deliveryLat': raw['delivery_lat'] ?? raw['deliveryLat'],
            'deliveryLng': raw['delivery_lng'] ?? raw['deliveryLng'],
            'clientName': raw['client_name'] ?? raw['clientName'],
            'clientPhone': raw['client_phone'] ?? raw['clientPhone'],
            'total': total,
            'items': raw['items'],
          };
          _copyOfferTimeKeys(raw, payloadMap);

          await plugin.show(
            id: dedupKey.hashCode,
            title: '🛵 GO212 GoEat — $total DH',
            body: '$restName → $delivAddr',
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                'driver_missions',
                'Livraisons GoEat',
                channelDescription: 'Nouvelles livraisons GoEat disponibles',
                icon: 'ic_notification',
                largeIcon: DrawableResourceAndroidBitmap('go212_splash'),
                color: Color(0xFFE65100),
                importance: Importance.max,
                priority: Priority.high,
                fullScreenIntent: true,
                playSound: true,
                enableVibration: true,
              ),
            ),
            payload: jsonEncode(payloadMap),
          );

          shownIds.add(dedupKey);
          shownList.add(dedupKey);
          dirty = true;
        }
      }

      if (dirty) {
        final capped = shownList.length > 100
            ? shownList.sublist(shownList.length - 100)
            : shownList;
        await AppStorage.instance.write(
          key: AppStorage.keyShownBookingIds,
          value: capped.join(','),
        );
      }
    } catch (_) {}
    return true;
  });
}

@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async => true;

// ─── Public Controller ──────────────────────────────────────────────────────
class BackgroundLocationService {
  BackgroundLocationService._();
  static final BackgroundLocationService instance =
      BackgroundLocationService._();

  bool _started = false;

  /// Configures WorkManager and the location-only foreground service once.
  ///
  /// Does NOT start tracking or register periodic jobs until authorized on-duty.
  static Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher);
    for (final legacyName in kLegacyPeriodicWorkUniqueNames) {
      try {
        await Workmanager().cancelByUniqueName(legacyName);
      } catch (_) {}
    }

    final plugin = FlutterLocalNotificationsPlugin();
    await _ensureTrackingChannel(plugin);

    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: backgroundServiceEntryPoint,
        isForegroundMode: true,
        autoStart: false,
        autoStartOnBoot: false,
        notificationChannelId: _kNotifChannelId,
        initialNotificationTitle: 'GO212 Driver',
        initialNotificationContent: 'Service actif — Suivi de position',
        foregroundServiceNotificationId: _kNotifId,
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: backgroundServiceEntryPoint,
        onBackground: _onIosBackground,
      ),
    );

    if (await service.isRunning()) {
      final auth = await _readActiveDriverAuth();
      if (auth == null) {
        service.invoke('stopService');
      }
    }
  }

  /// Starts location FGS & periodic WorkManager ONLY when authenticated,
  /// on duty, location services are enabled, and location permission is granted.
  Future<bool> startIfAuthorizedAndPermitted({
    bool appInForeground = true,
  }) async {
    final auth = await _readActiveDriverAuth();
    if (auth == null) return false;

    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return false;

    final perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return false;
    }

    final plugin = FlutterLocalNotificationsPlugin();
    await _ensureTrackingChannel(plugin);

    final service = FlutterBackgroundService();
    final running = await service.isRunning();
    if (!running) {
      await service.startService();
    }
    service.invoke('appLifecycle', {'foreground': appInForeground});

    // Phase D1.6.2: Never schedule periodic WorkManager tasks that could
    // silently reactivate presence when Wi-Fi returns after closing the app.
    if (!_started) {
      try {
        await Workmanager().cancelByUniqueName(_kPeriodicWorkUniqueName);
      } catch (_) {}
      _started = true;
    }
    return true;
  }

  /// Notifies the background isolate whether the main UI isolate is foregrounded.
  void setAppInForeground(bool inForeground) {
    try {
      FlutterBackgroundService()
          .invoke('appLifecycle', {'foreground': inForeground});
    } catch (_) {}
  }

  /// Stops the foreground service and cancels ALL WorkManager tasks.
  Future<void> stop() async {
    _started = false;
    try {
      FlutterBackgroundService().invoke('stopService');
    } catch (_) {}
    try {
      await Workmanager().cancelAll();
    } catch (_) {}
  }
}
