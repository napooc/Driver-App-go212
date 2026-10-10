// lib/core/services/background_location_service.dart
//
// GO212 Driver — Enterprise Background Location Service
//
// Layers:
//   1. Foreground (app open)   → DriverSocketService handles GPS via Socket.IO
//   2. Background (minimized)  → This service: HTTP POST every 10s via flutter_background_service
//   3. Killed app              → WorkManager task every 15min (Android minimum)
//
// Why HTTP and not Socket.IO in background?
//   Socket.IO requires a persistent TCP connection which Android aggressively
//   kills in background. HTTP POST is fire-and-forget — much more reliable.

import 'dart:async';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:ui';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:workmanager/workmanager.dart';
import 'package:driver_app/core/services/app_storage.dart';

// ─── WorkManager task name ────────────────────────────────────────────────
const _kLocationTask = 'go212_driver_location';

// ─── Notification channel for persistent foreground notification ──────────
const _kNotifChannelId   = 'go212_tracking';
const _kNotifChannelName = 'GO212 — Suivi actif';
const _kNotifId          = 888;

// ─── Flutter Background Service isolate entry point ───────────────────────
// This runs in a separate Dart isolate — cannot access Flutter UI
@pragma('vm:entry-point')
void backgroundServiceEntryPoint() {
  final service = FlutterBackgroundService();
  service.on('stopService').listen((_) => service.stopSelf());

  // Send GPS every 10 seconds
  Timer.periodic(const Duration(seconds: 10), (_) async {
    if (!(await service.isRunning())) return;
    await _sendLocation();
    service.invoke('location_tick', {'ts': DateTime.now().toIso8601String()});
  });
}

// ─── Send one GPS fix to backend ─────────────────────────────────────────
Future<void> _sendLocation() async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) return;

    final storage = AppStorage.instance;
    final token = await storage.read(key: 'access_token');
    if (token == null || token.isEmpty) return;

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      timeLimit: const Duration(seconds: 8),
    );

    await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/v1/drivers/location'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'lat':     pos.latitude,
        'lng':     pos.longitude,
        'heading': pos.heading,
        'speed':   pos.speed,
      }),
    ).timeout(const Duration(seconds: 6));
  } catch (_) {
    // Silently ignore — network errors should not crash the background isolate
  }
}

// ─── WorkManager callback (killed app layer) ──────────────────────────────
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    if (taskName == _kLocationTask) {
      await _sendLocation();
    }
    return true;
  });
}

// ─── Public API ───────────────────────────────────────────────────────────
class BackgroundLocationService {
  BackgroundLocationService._();
  static final instance = BackgroundLocationService._();

  bool _initialized = false;

  /// Call once on app startup (before runApp or in main())
  static Future<void> initialize() async {
    // WorkManager: killed-app layer (15-min minimum on Android)
    await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

    // flutter_background_service: background layer (10s interval)
    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: backgroundServiceEntryPoint,
        isForegroundMode: true,
        autoStart: false, // we start it explicitly on login
        notificationChannelId: _kNotifChannelId,
        initialNotificationTitle: 'GO212 Driver',
        initialNotificationContent: 'Suivi de position actif',
        foregroundServiceNotificationId: _kNotifId,
        foregroundServiceTypes: [AndroidForegroundType.location],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: backgroundServiceEntryPoint,
        onBackground: _onIosBackground,
      ),
    );
  }

  /// Start GPS tracking — call after successful login
  Future<void> start() async {
    if (_initialized) return;
    _initialized = true;

    // Show persistent notification channel
    await _ensureNotificationChannel();

    // Start background service (minimized app)
    await FlutterBackgroundService().startService();

    // Register WorkManager periodic task (killed app)
    await Workmanager().registerPeriodicTask(
      _kLocationTask,
      _kLocationTask,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: false,
      ),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }

  /// Stop GPS tracking — call on logout
  Future<void> stop() async {
    _initialized = false;
    FlutterBackgroundService().invoke('stopService');
    await Workmanager().cancelByUniqueName(_kLocationTask);
  }

  Future<void> _ensureNotificationChannel() async {
    final plugin = FlutterLocalNotificationsPlugin();
    const androidChannel = AndroidNotificationChannel(
      _kNotifChannelId,
      _kNotifChannelName,
      description: 'GO212 envoie votre position au serveur en arrière-plan',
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
}

// iOS background handler (no-op on Android)
@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async {
  return true;
}
