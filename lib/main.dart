import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/repositories/auth_repository.dart';
import 'package:driver_app/core/repositories/mission_repository.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/core/widgets/offer_countdown_builder.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/features/splash/splash_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:workmanager/workmanager.dart';

/// Root navigator key — shows modals on ANY screen.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Local notification plugin (shared in main isolate).
final FlutterLocalNotificationsPlugin _notifPlugin =
    FlutterLocalNotificationsPlugin();

/// Pending notification payload when app cold-started from a tapped notification.
Map<String, dynamic>? _pendingNotificationData;

/// Pending FCM message from cold-start notification tap.
RemoteMessage? _pendingFcmMessage;

// ─────────────────────────────────────────────────────────────────────────────
// FCM BACKGROUND HANDLER (app killed + FCM data message arrives)
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  final title = message.data['title']?.toString() ?? 'GO212 Driver';
  final body =
      message.data['body']?.toString() ?? 'Nouvelle commande assignée';
  if (body.isEmpty) return;

  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('ic_notification');
  await plugin.initialize(const InitializationSettings(android: androidInit));

  await plugin.show(
    DateTime.now().millisecondsSinceEpoch % 2147483647,
    title,
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'go212_bookings',
        'Commandes GO212',
        channelDescription: 'Nouvelles commandes assignées au chauffeur',
        importance: Importance.max,
        priority: Priority.high,
        fullScreenIntent: true,
        icon: 'ic_notification',
        largeIcon: DrawableResourceAndroidBitmap('go212_splash'),
        color: Color(0xFF007832),
        enableVibration: true,
        playSound: true,
      ),
    ),
    payload: jsonEncode(message.data),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// WORKMANAGER BACKGROUND TASK (runs every 15 min when app is killed)
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      const androidSettings = AndroidInitializationSettings('ic_notification');
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        const InitializationSettings(android: androidSettings),
      );

      final token = await AppStorage.getToken();
      if (token == null || token.isEmpty) return true;

      final shownRaw =
          await AppStorage.instance.read(key: AppStorage.keyShownBookingIds) ??
              '';
      final shownList = shownRaw
          .split(',')
          .where((id) => id.isNotEmpty)
          .toList();
      final shownIds = shownList.toSet();

      final res = await http
          .get(
            Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/driver/bookings/active'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) return true;

      final body = jsonDecode(res.body);
      final bookings = (body is Map && body['data'] is List)
          ? body['data'] as List
          : const [];

      for (final raw in bookings) {
        if (raw is! Map) continue;
        final bookingId = raw['id']?.toString() ?? '';
        final status = raw['status']?.toString() ?? '';
        if (bookingId.isEmpty) continue;
        if (shownIds.contains(bookingId)) continue;
        if (!['pending', 'accepted'].contains(status)) continue;

        final pack = raw['pack_name']?.toString() ?? 'GoWash';
        final price = (raw['price'] as num?)?.toStringAsFixed(0) ?? '0';
        final veh = raw['vehicle_type']?.toString() ?? 'Véhicule';

        final payloadMap = <String, dynamic>{
          'type': 'booking_assigned',
          'bookingId': bookingId,
          'pack_name': raw['pack_name'],
          'vehicle_type': raw['vehicle_type'],
          'brand_name': raw['brand_name'],
          'price': raw['price'],
          'client_name': raw['client_name'],
          'client_phone': raw['client_phone'],
          'selected_date': raw['selected_date'],
          'selected_time': raw['selected_time'],
          if (raw['offerExpiresAt'] != null)
            'offerExpiresAt': raw['offerExpiresAt'],
          if (raw['offer_expires_at'] != null)
            'offer_expires_at': raw['offer_expires_at'],
          if (raw['expiresAt'] != null) 'expiresAt': raw['expiresAt'],
          if (raw['expires_at'] != null) 'expires_at': raw['expires_at'],
        };

        await plugin.show(
          bookingId.hashCode,
          'GO212 — Nouvelle commande $price DH',
          'Pack $pack · $veh · Ouvrez l\'app pour confirmer',
          const NotificationDetails(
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

        shownIds.add(bookingId);
        shownList.add(bookingId);
      }

      // Cap persisted dedup history to the most recent 100 bookings.
      final capped = shownList.length > 100
          ? shownList.sublist(shownList.length - 100)
          : shownList;
      await AppStorage.instance.write(
        key: AppStorage.keyShownBookingIds,
        value: capped.join(','),
      );
    } catch (_) {}
    return true;
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// FOREGROUND NOTIFICATIONS
// ─────────────────────────────────────────────────────────────────────────────
Future<void> _initNotifications() async {
  const androidSettings = AndroidInitializationSettings('ic_notification');
  const initSettings = InitializationSettings(android: androidSettings);

  await _notifPlugin.initialize(
    initSettings,
    onDidReceiveNotificationResponse: (details) {
      final payload = details.payload;
      if (payload == null) return;
      try {
        final data = Map<String, dynamic>.from(jsonDecode(payload) as Map);
        final type = (data['type']?.toString() ?? '').toLowerCase();
        final nav = navigatorKey.currentState;
        if (type == 'goeat' || type == 'goeat_delivery_request') {
          if (nav != null) {
            _showGoEatModal(data);
          } else {
            _pendingNotificationData = {'_type': 'goeat', ...data};
          }
        } else {
          if (nav != null) {
            _showBookingModal(data);
          } else {
            _pendingNotificationData = data;
          }
        }
      } catch (_) {}
    },
  );

  final androidPlugin = _notifPlugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
}

Future<void> _showBookingNotification(Map<String, dynamic> data) async {
  final pack = data['pack_name']?.toString() ?? 'GoWash';
  final price =
      double.tryParse(data['price']?.toString() ?? '0')?.toStringAsFixed(0) ??
          '0';
  final veh = data['vehicle_type']?.toString() ?? 'Véhicule';

  const androidDetails = AndroidNotificationDetails(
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
    ticker: 'Nouvelle commande GO212',
  );

  await _notifPlugin.show(
    data['bookingId'].hashCode,
    'GO212 — Nouvelle commande $price DH',
    'Pack $pack · $veh · Confirmer maintenant',
    const NotificationDetails(android: androidDetails),
    payload: jsonEncode(data),
  );
}

Future<void> _showGoEatNotification(Map<String, dynamic> data) async {
  final restName = data['restaurantName']?.toString() ?? 'Restaurant';
  final delivAddr = data['deliveryAddress']?.toString() ?? 'Livraison';
  final total = data['total']?.toString() ?? '0';

  const androidDetails = AndroidNotificationDetails(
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
    ticker: 'Livraison GoEat disponible',
  );

  await _notifPlugin.show(
    data['orderId'].hashCode,
    '🛵 GO212 GoEat — $total DH',
    '$restName → $delivAddr',
    const NotificationDetails(android: androidDetails),
    payload: jsonEncode({'type': 'goeat', ...data}),
  );
}

void _showErrorSnack(String msg) {
  final ctx = navigatorKey.currentContext;
  if (ctx == null || !ctx.mounted) return;
  ScaffoldMessenger.of(ctx).showSnackBar(
    SnackBar(
      content: Text(msg),
      backgroundColor: Colors.redAccent,
      duration: const Duration(seconds: 4),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MODALS (wired to MissionOfferCoordinator + MissionRepository)
// ─────────────────────────────────────────────────────────────────────────────
void _showGoEatModal(Map<String, dynamic> data) {
  final nav = navigatorKey.currentState;
  final orderId = data['orderId']?.toString() ?? '';
  if (nav == null || orderId.isEmpty) return;

  final route = PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    pageBuilder: (_, __, ___) => _GoEatModalPage(
      data: data,
      onAccept: () {
        if (nav.canPop()) nav.pop();
        _doAcceptGoEat(data);
      },
      onReject: () {
        if (nav.canPop()) nav.pop();
        _doRejectGoEat(data);
      },
    ),
    transitionsBuilder: (_, anim, __, child) => SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );

  MissionOfferCoordinator.instance.registerActiveOffer(
    service: 'goeat',
    id: orderId,
    onDismiss: () {
      if (route.isCurrent) {
        nav.pop();
      } else if (route.isActive) {
        nav.removeRoute(route);
      }
    },
  );

  nav.push(route).whenComplete(() {
    MissionOfferCoordinator.instance.clearActiveOffer(orderId);
  });
}

Future<void> _doRejectGoEat(Map<String, dynamic> data) async {
  final orderId = data['orderId']?.toString() ?? '';
  if (orderId.isNotEmpty) {
    MissionOfferCoordinator.instance.markGoEatShown(orderId);
  }
}

Future<void> _doAcceptGoEat(Map<String, dynamic> data) async {
  final orderId = data['orderId']?.toString() ?? '';
  if (orderId.isEmpty) return;

  final result = await MissionRepository.instance.acceptGoEat(data);
  MissionOfferCoordinator.instance.markGoEatShown(orderId);

  if (!result.success || result.mission == null) {
    _showErrorSnack(result.errorMessage ?? 'Impossible d\'accepter la commande.');
    return;
  }

  final mission = result.mission!;
  DriverStore.instance.addMission(mission);
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: mission)),
  );
}

void _showBookingModal(Map<String, dynamic> data) {
  final nav = navigatorKey.currentState;
  final bookingId = data['bookingId']?.toString() ?? '';
  if (nav == null || bookingId.isEmpty) return;

  final route = PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: false,
    barrierColor: Colors.black54,
    pageBuilder: (_, __, ___) => _BookingModalPage(
      data: data,
      onAccept: () {
        if (nav.canPop()) nav.pop();
        _doAccept(data);
      },
      onReject: () {
        if (nav.canPop()) nav.pop();
        _doReject(data);
      },
    ),
    transitionsBuilder: (_, anim, __, child) => SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );

  MissionOfferCoordinator.instance.registerActiveOffer(
    service: 'gowash',
    id: bookingId,
    onDismiss: () {
      if (route.isCurrent) {
        nav.pop();
      } else if (route.isActive) {
        nav.removeRoute(route);
      }
    },
  );

  nav.push(route).whenComplete(() {
    MissionOfferCoordinator.instance.clearActiveOffer(bookingId);
  });
}

Future<void> _doReject(Map<String, dynamic> data) async {
  final bookingId = data['bookingId']?.toString() ?? '';
  if (bookingId.isEmpty) return;
  await MissionRepository.instance.rejectGoWash(bookingId);
}

Future<void> _doAccept(Map<String, dynamic> data) async {
  final bookingId = data['bookingId']?.toString() ?? '';
  if (bookingId.isEmpty) return;

  final result = await MissionRepository.instance.acceptGoWash(data);
  if (!result.success || result.mission == null) {
    _showErrorSnack(
      result.errorMessage ?? 'Impossible d\'accepter la mission GoWash.',
    );
    return;
  }

  final mission = result.mission!;
  MissionOfferCoordinator.instance.markGoWashShown(bookingId);
  DriverStore.instance.addMission(mission);
  DriverSocketService.instance.sendStatus(bookingId, 'accepted');

  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: mission)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// FOREGROUND SERVICE (background socket notifications)
// ─────────────────────────────────────────────────────────────────────────────
Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'go212_foreground',
    'Service en arrière-plan',
    description: 'Maintient la connexion pour recevoir les commandes',
    importance: Importance.low,
  );

  final plugin = FlutterLocalNotificationsPlugin();
  await plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      isForegroundMode: true,
      notificationChannelId: 'go212_foreground',
      initialNotificationTitle: 'GO212 Driver',
      initialNotificationContent: 'En ligne — Prêt pour les commandes',
      foregroundServiceNotificationId: 888,
      foregroundServiceTypes: [AndroidForegroundType.dataSync],
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  io.Socket? bgSocket;
  // Register stopService BEFORE checking auth token so logout always stops cleanly.
  service.on('stopService').listen((_) {
    bgSocket?.disconnect();
    bgSocket?.dispose();
    bgSocket = null;
    service.stopSelf();
  });

  final bgNotif = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('ic_notification');
  await bgNotif.initialize(const InitializationSettings(android: androidInit));

  final androidPlugin = bgNotif.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.createNotificationChannel(
    const AndroidNotificationChannel(
      'go212_bookings',
      'Commandes GO212',
      description: 'Nouvelles commandes assignées au chauffeur',
      importance: Importance.max,
    ),
  );
  await androidPlugin?.createNotificationChannel(
    const AndroidNotificationChannel(
      'driver_missions',
      'Livraisons GoEat',
      description: 'Nouvelles livraisons GoEat disponibles',
      importance: Importance.max,
    ),
  );

  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((_) {
      service.setAsForegroundService();
    });
    service.on('setAsBackground').listen((_) {
      service.setAsBackgroundService();
    });
  }

  try {
    final token = await AppStorage.getToken();
    if (token == null || token.isEmpty) return;

    final claims = JwtDecoder.parseClaims(token);
    final driverId = claims?.subject ?? '';
    if (driverId.isEmpty) return;

    bgSocket = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setPath('/socket.io/')
          .setAuth({'token': 'Bearer $token'})
          .build(),
    );

    bgSocket!.onConnect((_) {
      bgSocket?.emit('join_driver', {'driverId': driverId});
    });

    bgSocket!.on('booking_assigned', (data) async {
      try {
        final bookingMap = Map<String, dynamic>.from(data as Map);
        final pack = bookingMap['pack_name']?.toString() ?? 'GoWash';
        final price = double.tryParse(bookingMap['price']?.toString() ?? '0')
                ?.toStringAsFixed(0) ??
            '0';
        final veh = bookingMap['vehicle_type']?.toString() ?? 'Véhicule';

        await bgNotif.show(
          DateTime.now().millisecondsSinceEpoch % 2147483647,
          'GO212 — Nouvelle commande $price DH',
          'Pack $pack · $veh · Confirmer maintenant',
          const NotificationDetails(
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
          payload: jsonEncode(bookingMap),
        );
      } catch (e) {
        debugPrint('Background booking notification error: $e');
      }
    });

    bgSocket!.on('goeat_delivery_request', (data) async {
      try {
        final orderData = Map<String, dynamic>.from(data as Map);
        final orderId = orderData['orderId']?.toString() ?? '';
        final restName = orderData['restaurantName']?.toString() ?? 'Restaurant';
        final delivAddr =
            orderData['deliveryAddress']?.toString() ?? 'Livraison';
        final total = orderData['total']?.toString() ?? '0';

        await bgNotif.show(
          orderId.isEmpty
              ? DateTime.now().millisecondsSinceEpoch % 2147483647
              : orderId.hashCode,
          '🛵 GO212 GoEat — $total DH',
          '$restName → $delivAddr',
          const NotificationDetails(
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
              ticker: 'Livraison GoEat disponible',
            ),
          ),
          payload: jsonEncode({'type': 'goeat', ...orderData}),
        );
      } catch (e) {
        debugPrint('GoEat background notification error: $e');
      }
    });

    bgSocket!.connect();
  } catch (e) {
    debugPrint('Background service error: $e');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PLATFORM HOOKS & MAIN
// ─────────────────────────────────────────────────────────────────────────────
Future<String?> _readFcmTokenSafe() async {
  try {
    String? token = await FirebaseMessaging.instance.getToken();
    if (token == null) {
      await FirebaseMessaging.instance.deleteToken();
      await Future<void>.delayed(const Duration(seconds: 2));
      token = await FirebaseMessaging.instance.getToken();
    }
    return token;
  } catch (_) {
    return null;
  }
}

Future<void> _stopBackgroundWork() async {
  try {
    FlutterBackgroundService().invoke('stopService');
  } catch (_) {}
  try {
    await Workmanager().cancelAll();
  } catch (_) {}
}

bool _sessionExpiryRedirectInFlight = false;

void _handleSessionExpired() {
  if (_sessionExpiryRedirectInFlight) return;
  _sessionExpiryRedirectInFlight = true;
  unawaited(
    AuthRepository.instance.logout(callBackend: false).whenComplete(() {
      _sessionExpiryRedirectInFlight = false;
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  SystemChrome.setPreferredOrientations(
    [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
  );

  // Wire UI-agnostic platform hooks before app startup.
  AuthRepository.instance.configurePlatformHooks(
    readFcmToken: _readFcmTokenSafe,
    stopBackgroundWork: _stopBackgroundWork,
  );
  DriverApiClient.instance.onSessionExpired = _handleSessionExpired;

  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);

  await _initNotifications();
  await initializeService();

  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    'go212-booking-check',
    'checkNewBookings',
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.keep,
  );

  DriverSocketService.onBookingAssignedGlobal = (data) {
    HapticFeedback.heavyImpact();
    _showBookingModal(data);
    try {
      _showBookingNotification(data);
    } catch (e) {
      debugPrint('GoWash notif error: $e');
    }
  };

  DriverSocketService.onGoEatDeliveryRequestGlobal = (data) {
    HapticFeedback.heavyImpact();
    _showGoEatModal(data);
    try {
      _showGoEatNotification(data);
    } catch (e) {
      debugPrint('GoEat notif error: $e');
    }
  };

  // Auto-dismiss an open GoEat modal if another driver wins the delivery.
  DriverSocketService.onGoEatDeliveryAcceptedGlobal = (orderId) {
    MissionOfferCoordinator.instance.dismissGoEatOfferIfActive(orderId);
  };

  FirebaseMessaging.onMessage.listen(_handleFcmMessage);

  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    Future.delayed(
      const Duration(milliseconds: 600),
      () => _handleFcmMessage(message),
    );
  });

  final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
  if (initialMessage != null) {
    _pendingFcmMessage = initialMessage;
  }

  runApp(const Go212DriverApp());

  // Authenticated-only FCM registration (no anonymous pre-login writes).
  unawaited(AuthRepository.instance.registerCurrentFcmToken());

  FirebaseMessaging.instance.onTokenRefresh.listen(
    (_) => AuthRepository.instance.registerCurrentFcmToken(),
  );
}

void _handleFcmMessage(RemoteMessage message) {
  final type = message.data['type']?.toString() ?? '';
  if (type == 'GOEAT_DELIVERY_REQUEST') {
    final data = Map<String, dynamic>.from(message.data);
    final orderId = data['orderId']?.toString() ?? '';
    if (orderId.isEmpty) return;
    if (!MissionOfferCoordinator.instance.markGoEatShown(orderId)) return;
    HapticFeedback.heavyImpact();
    final nav = navigatorKey.currentState;
    if (nav != null) {
      _showGoEatModal(data);
    } else {
      _pendingFcmMessage = RemoteMessage(
        data: {'type': 'GOEAT_DELIVERY_REQUEST', ...data},
      );
    }
  } else if (type == 'booking_assigned') {
    final data = Map<String, dynamic>.from(message.data);
    final bookingId = data['bookingId']?.toString() ?? '';
    if (bookingId.isEmpty) return;
    if (!MissionOfferCoordinator.instance.markGoWashShown(bookingId)) return;
    HapticFeedback.heavyImpact();
    final nav = navigatorKey.currentState;
    if (nav != null) {
      _showBookingModal(data);
    } else {
      _pendingNotificationData = data;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ROOT APP
// ─────────────────────────────────────────────────────────────────────────────
class Go212DriverApp extends StatefulWidget {
  const Go212DriverApp({super.key});
  @override
  State<Go212DriverApp> createState() => _Go212DriverAppState();
}

class _Go212DriverAppState extends State<Go212DriverApp>
    with WidgetsBindingObserver {
  Timer? _pendingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (_pendingNotificationData != null || _pendingFcmMessage != null) {
      _pendingTimer = Timer(const Duration(milliseconds: 3500), () {
        if (!mounted) return;
        if (_pendingNotificationData != null) {
          final data = _pendingNotificationData!;
          _pendingNotificationData = null;
          if (data['_type'] == 'goeat') {
            _showGoEatModal(data);
          } else {
            _showBookingModal(data);
          }
        }
        if (_pendingFcmMessage != null) {
          final msg = _pendingFcmMessage!;
          _pendingFcmMessage = null;
          _handleFcmMessage(msg);
        }
      });
    }
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      DriverSocketService.instance.checkPendingBookings();
      DriverSocketService.instance.checkPendingGoEatOrders();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GO212 Driver',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      navigatorKey: navigatorKey,
      home: const SplashScreen(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GOWASH BOOKING MODAL (wall-clock OfferCountdownBuilder)
// ─────────────────────────────────────────────────────────────────────────────
class _BookingModalPage extends StatefulWidget {
  const _BookingModalPage({
    required this.data,
    required this.onAccept,
    required this.onReject,
  });

  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  State<_BookingModalPage> createState() => _BookingModalPageState();
}

class _BookingModalPageState extends State<_BookingModalPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(widget.data['price']?.toString() ?? '0') ?? 0;
    final pack = widget.data['pack_name']?.toString() ?? 'GoWash';
    final veh = widget.data['vehicle_type']?.toString() ?? 'Véhicule';
    final rawId = widget.data['bookingId']?.toString() ?? '';
    final shortId = rawId.length >= 8
        ? rawId.substring(0, 8).toUpperCase()
        : rawId.toUpperCase();

    return OfferCountdownBuilder(
      data: widget.data,
      onAccept: widget.onAccept,
      onReject: widget.onReject,
      builder: (context, countdown) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A1628),
                    Color(0xFF0D1F3C),
                    Color(0xFF071018),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.6),
                    blurRadius: 40,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00E5B0), Color(0xFF00A878)],
                        ),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'NOUVELLE COMMANDE',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Row(children: [
                      AnimatedBuilder(
                        animation: _pulseCtrl,
                        builder: (_, __) => Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              colors: [Color(0xFF00E5B0), Color(0xFF00703F)],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00C07F).withOpacity(
                                  0.25 + 0.25 * _pulseCtrl.value,
                                ),
                                blurRadius: 18 + 14 * _pulseCtrl.value,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.local_car_wash_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mission GoWash',
                              style: GoogleFonts.outfit(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 22,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              'Confirmer maintenant',
                              style: GoogleFonts.inter(
                                color: const Color(0xFF00E5B0),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: Stack(alignment: Alignment.center, children: [
                          CircularProgressIndicator(
                            value: countdown.progress,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            valueColor: AlwaysStoppedAnimation(
                              countdown.isUrgent
                                  ? const Color(0xFFFF3D3D)
                                  : const Color(0xFF00C07F),
                            ),
                            strokeWidth: 3.5,
                          ),
                          Text(
                            '${countdown.remainingSeconds}',
                            style: GoogleFonts.outfit(
                              color: countdown.isUrgent
                                  ? const Color(0xFFFF3D3D)
                                  : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    Row(children: [
                      Flexible(child: _chip(Icons.directions_car_rounded, veh)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: _chip(Icons.cleaning_services_rounded, pack),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF00E5B0), Color(0xFF00703F)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF00C07F).withOpacity(0.35),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: Text(
                          '${price.toStringAsFixed(0)} DH',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ]),
                    if (shortId.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '#$shortId',
                          style: GoogleFonts.inter(
                            color: Colors.white24,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: countdown.reject,
                          child: Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.07),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.12),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Refuser',
                              style: GoogleFonts.outfit(
                                color: Colors.white54,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          onTap: countdown.accept,
                          child: Container(
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF00E5B0), Color(0xFF00703F)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFF00C07F).withOpacity(0.45),
                                  blurRadius: 18,
                                  offset: const Offset(0, 7),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Accepter',
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white54, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ]),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// GOEAT DELIVERY REQUEST MODAL (wall-clock OfferCountdownBuilder)
// ─────────────────────────────────────────────────────────────────────────────
class _GoEatModalPage extends StatefulWidget {
  const _GoEatModalPage({
    required this.data,
    required this.onAccept,
    required this.onReject,
  });

  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  State<_GoEatModalPage> createState() => _GoEatModalPageState();
}

class _GoEatModalPageState extends State<_GoEatModalPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restName =
        widget.data['restaurantName']?.toString() ?? 'Restaurant';
    final delivAddr =
        widget.data['deliveryAddress']?.toString() ?? 'Destination';
    final clientName = widget.data['clientName']?.toString() ?? '';
    final fee = double.tryParse(widget.data['total']?.toString() ?? '0') ?? 0.0;
    final rawId = widget.data['orderId']?.toString() ?? '';
    final shortId = rawId.length >= 8
        ? rawId.substring(0, 8).toUpperCase()
        : rawId.toUpperCase();

    const deepOrange = Color(0xFFE65100);
    const orange = Color(0xFFFF6D00);
    const lightOrange = Color(0xFFFF9E40);

    return OfferCountdownBuilder(
      data: widget.data,
      onAccept: widget.onAccept,
      onReject: widget.onReject,
      builder: (context, countdown) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF1A0A00),
                    Color(0xFF2D1200),
                    Color(0xFF0F0500),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.65),
                    blurRadius: 40,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [orange, deepOrange],
                        ),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'LIVRAISON GOEAT DISPONIBLE',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Row(children: [
                      AnimatedBuilder(
                        animation: _pulseCtrl,
                        builder: (_, __) => Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              colors: [lightOrange, deepOrange],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: orange.withOpacity(
                                  0.25 + 0.25 * _pulseCtrl.value,
                                ),
                                blurRadius: 18 + 14 * _pulseCtrl.value,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.delivery_dining_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mission GoEat',
                              style: GoogleFonts.outfit(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 22,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              'Confirmez maintenant pour accepter',
                              style: GoogleFonts.inter(
                                color: lightOrange,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        height: 56,
                        child: Stack(alignment: Alignment.center, children: [
                          CircularProgressIndicator(
                            value: countdown.progress,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            valueColor: AlwaysStoppedAnimation(
                              countdown.isUrgent
                                  ? const Color(0xFFFF3D3D)
                                  : orange,
                            ),
                            strokeWidth: 3.5,
                          ),
                          Text(
                            '${countdown.remainingSeconds}',
                            style: GoogleFonts.outfit(
                              color: countdown.isUrgent
                                  ? const Color(0xFFFF3D3D)
                                  : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.1)),
                      ),
                      child: Column(children: [
                        Row(children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: orange.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.restaurant_rounded,
                              color: lightOrange,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RETRAIT',
                                  style: GoogleFonts.inter(
                                    color: Colors.white38,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                Text(
                                  restName,
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ]),
                        const SizedBox(height: 10),
                        Row(children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: orange.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: lightOrange,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'LIVRAISON',
                                  style: GoogleFonts.inter(
                                    color: Colors.white38,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                Text(
                                  delivAddr,
                                  style: GoogleFonts.outfit(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ]),
                        if (clientName.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: orange.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: lightOrange,
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'CLIENT',
                                    style: GoogleFonts.inter(
                                      color: Colors.white38,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                  Text(
                                    clientName,
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ]),
                        ],
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                deepOrange.withOpacity(0.3),
                                orange.withOpacity(0.15),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: orange.withOpacity(0.4)),
                          ),
                          child: Column(children: [
                            Text(
                              'FRAIS DE LIVRAISON',
                              style: GoogleFonts.inter(
                                color: Colors.white38,
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${fee.toStringAsFixed(0)} DH',
                              style: GoogleFonts.outfit(
                                color: lightOrange,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ]),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.1)),
                        ),
                        child: Column(children: [
                          Text(
                            'REF',
                            style: GoogleFonts.inter(
                              color: Colors.white38,
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '#$shortId',
                            style: GoogleFonts.inter(
                              color: Colors.white54,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 20),
                    Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: countdown.reject,
                          child: Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.07),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.12),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'Refuser',
                              style: GoogleFonts.outfit(
                                color: Colors.white54,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          onTap: countdown.accept,
                          child: AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (_, __) => Container(
                              height: 56,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [lightOrange, orange, deepOrange],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: orange.withOpacity(
                                      0.45 + 0.15 * _pulseCtrl.value,
                                    ),
                                    blurRadius: 18 + 8 * _pulseCtrl.value,
                                    offset: const Offset(0, 7),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.delivery_dining_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Accepter',
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
