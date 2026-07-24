import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/features/splash/splash_screen.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

/// Root navigator key — shows modals on ANY screen
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Local notification plugin (shared between foreground and background)
final FlutterLocalNotificationsPlugin _notifPlugin =
    FlutterLocalNotificationsPlugin();

/// Pending notification payload when app cold-started from a tapped notification
Map<String, dynamic>? _pendingNotificationData;

// ─────────────────────────────────────────────────────────────────────────────
// FCM BACKGROUND HANDLER (runs when app is KILLED and FCM data message arrives)
// Must be top-level function and annotated with @pragma
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  final title = message.data['title'] ?? 'GO212 Driver';
  final body  = message.data['body']  ?? 'Nouvelle commande assignée';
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
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// BACKGROUND TASK (runs even when app is KILLED)
// Workmanager fires this every 15 minutes
// @pragma ensures this function is preserved in release builds
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      // Init notifications in background isolate
      const androidSettings = AndroidInitializationSettings('ic_notification');
      await FlutterLocalNotificationsPlugin().initialize(
        const InitializationSettings(android: androidSettings),
      );

      // Read stored token
      const storage = FlutterSecureStorage();
      final token = await storage.read(key: 'access_token');
      if (token == null || token.isEmpty) return true;

      // Read last shown booking IDs from storage
      final shownRaw = await storage.read(key: 'shown_booking_ids') ?? '';
      final shownIds = shownRaw.isNotEmpty ? shownRaw.split(',').toSet() : <String>{};

      // Fetch active bookings from API
      final res = await http.get(
        Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/driver/bookings/active'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) return true;

      final body = jsonDecode(res.body);
      final bookings = (body['data'] as List?) ?? [];

      for (final booking in bookings) {
        final bookingId = booking['id']?.toString() ?? '';
        final status = booking['status']?.toString() ?? '';
        if (bookingId.isEmpty) continue;
        if (shownIds.contains(bookingId)) continue;
        if (!['pending', 'accepted'].contains(status)) continue;

        // This booking is new — show system notification
        final pack  = booking['pack_name']?.toString() ?? 'GoWash';
        final price = (booking['price'] as num?)?.toStringAsFixed(0) ?? '0';
        final veh   = booking['vehicle_type']?.toString() ?? 'Véhicule';

        await FlutterLocalNotificationsPlugin().show(
          bookingId.hashCode,
          'GO212 — Nouvelle commande $price MAD',
          'Pack $pack · $veh · Ouvrez l\'app pour confirmer',
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'go212_bookings',
              'Commandes GO212',
              channelDescription: 'Nouvelles commandes assignées',
              icon: 'ic_notification',
              largeIcon: DrawableResourceAndroidBitmap('go212_splash'),
              color: Color(0xFF007832), // GO212 green
              importance: Importance.max,
              priority: Priority.high,
              fullScreenIntent: true,
              playSound: true,
              enableVibration: true,
            ),
          ),
        );

        // Mark as shown so we don't re-notify
        shownIds.add(bookingId);
      }

      // Persist shown IDs
      await storage.write(key: 'shown_booking_ids', value: shownIds.join(','));
    } catch (e) {
      // Swallow errors in background — can't crash
    }
    return true;
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// FOREGROUND NOTIFICATIONS (app is open or in background)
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
        final nav = navigatorKey.currentState;
        if (nav != null) {
          _showBookingModal(data);
        } else {
          _pendingNotificationData = data;
        }
      } catch (_) {}
    },
  );

  final androidPlugin = _notifPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.requestNotificationsPermission();
}

Future<void> _showBookingNotification(Map<String, dynamic> data) async {
  final pack  = data['pack_name']?.toString() ?? 'GoWash';
  final price = double.tryParse(data['price']?.toString() ?? '0')
                    ?.toStringAsFixed(0) ?? '0';
  final veh   = data['vehicle_type']?.toString() ?? 'Véhicule';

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
    'GO212 — Nouvelle commande $price MAD',
    'Pack $pack · $veh · Confirmer maintenant',
    const NotificationDetails(android: androidDetails),
    payload: jsonEncode(data),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MODAL — pushed as transparent route, visible on ANY tab
// ─────────────────────────────────────────────────────────────────────────────
void _showBookingModal(Map<String, dynamic> data) {
  final nav = navigatorKey.currentState;
  if (nav == null) return;
  nav.push(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      pageBuilder: (_, __, ___) => _BookingModalPage(
        data: data,
        onAccept: () { nav.pop(); _doAccept(data); },
        onReject: () { nav.pop(); _doReject(data); },
      ),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 1), end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ACCEPT / REJECT
// ─────────────────────────────────────────────────────────────────────────────
Future<void> _doReject(Map<String, dynamic> data) async {
  final bookingId = data['bookingId'] as String?;
  if (bookingId == null) return;
  try {
    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'access_token');
    await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$bookingId/unassign'),
      headers: {'Authorization': 'Bearer $token'},
    );
  } catch (_) {}
}

Future<void> _doAccept(Map<String, dynamic> data) async {
  final bookingId = data['bookingId'] as String? ?? 'unknown';
  final price = double.tryParse(data['price']?.toString() ?? '0') ?? 0.0;

  try {
    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'access_token');
    await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$bookingId/status'),
      headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
      body: jsonEncode({'status': 'accepted'}),
    );
  } catch (_) {}

  final mission = Mission(
    id: bookingId,
    service: ServiceType.goWash,
    clientName:   data['client_name']?.toString()  ?? 'Client GoWash',
    clientPhone:  data['client_phone']?.toString() ?? '+212600000000',
    pickupAddress: 'Pack ${data['pack_name'] ?? 'Basic'} · ${data['vehicle_type'] ?? ''}',
    destinationAddress: 'Sur place · Casablanca',
    scheduledTime: DateTime.now(),
    price: price,
    distance: 2.5,
    estimatedMinutes: 5,
    status: MissionStatus.active,
    currentStep: DeliveryStep.accepted,
  );

  DriverStore.instance.addMission(mission);
  DriverSocketService.instance.sendStatus(bookingId, 'accepted');
  DriverSocketService.instance.acknowledgeBooking(bookingId);

  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: mission)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// FOREGROUND SERVICE (KEEPS SOCKET ALIVE 24/7)
// ─────────────────────────────────────────────────────────────────────────────
Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'go212_foreground',
    'Service en arrière-plan',
    description: 'Maintient la connexion pour recevoir les commandes',
    importance: Importance.low,
  );

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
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
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onStart,
    ),
  );
}

@pragma('vm:entry-point')
void onStart(ServiceInstance service) async {
  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((event) {
      service.setAsForegroundService();
    });
    service.on('setAsBackground').listen((event) {
      service.setAsBackgroundService();
    });
  }

  // Connect socket in background
  try {
    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'access_token');
    if (token == null) return;

    // Decode token to get driver ID
    final parts = token.split('.');
    if (parts.length != 3) return;
    final payloadString = utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    final payloadMap = jsonDecode(payloadString);
    final driverId = payloadMap['sub'];
    if (driverId == null) return;

    final IO.Socket bgSocket = IO.io(
      AppConfig.socketUrl,
      IO.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setPath('/socket.io/')
          .setAuth({'token': 'Bearer $token'})
          .build(),
    );

    bgSocket.onConnect((_) {
      bgSocket.emit('join_driver', {'driverId': driverId});
      print('🌐 Background service socket connected for driver: $driverId');
    });

    bgSocket.on('booking_assigned', (data) async {
      try {
        final bookingMap = Map<String, dynamic>.from(data);
        final pack  = bookingMap['pack_name']?.toString() ?? 'GoWash';
        final price = double.tryParse(bookingMap['price']?.toString() ?? '0')?.toStringAsFixed(0) ?? '0';
        final veh   = bookingMap['vehicle_type']?.toString() ?? 'Véhicule';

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
        );

        await FlutterLocalNotificationsPlugin().show(
          DateTime.now().millisecond,
          'GO212 — Nouvelle commande $price MAD',
          'Pack $pack · $veh · Confirmer maintenant',
          const NotificationDetails(android: androidDetails),
          payload: jsonEncode(bookingMap),
        );
      } catch (e) {
        print('Background notification error: $e');
      }
    });

    bgSocket.connect();
  } catch (e) {
    print('Background service error: $e');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN
// ─────────────────────────────────────────────────────────────────────────────
// ── FCM token registration helper ─────────────────────────────────────────
Future<void> _registerFcmToken() async {
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    const storage = FlutterSecureStorage();
    final accessToken = await storage.read(key: 'access_token');
    await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/v1/notifications/register-token'),
      headers: {
        'Content-Type': 'application/json',
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      },
      body: jsonEncode({
        'token': token,
        'platform': 'android',
        'app': 'driver',
      }),
    );
    print('✅ Driver FCM token registered: ${token.substring(0, 20)}...');
  } catch (e) {
    print('⚠️  Driver FCM token registration failed: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);

  // ── Firebase: must init before runApp, background handler must be registered first
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);

  await _initNotifications();
  await initializeService();

  // Register background task (fires every 15 min even when app is killed)
  await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
  await Workmanager().registerPeriodicTask(
    'go212-booking-check',
    'checkNewBookings',
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.keep,
  );

  // Global foreground/background socket callback
  DriverSocketService.onBookingAssignedGlobal = (data) {
    HapticFeedback.heavyImpact();
    
    // Show modal immediately so UI is 0s delay
    _showBookingModal(data);
    
    // Try to show notification, don't let it crash the modal
    try {
      _showBookingNotification(data);
    } catch (e) {
      debugPrint('Notification error: $e');
    }
  };

  runApp(const Go212DriverApp());

  // Register FCM token after app starts (non-blocking)
  Future.microtask(_registerFcmToken);

  // Refresh token when it rotates
  FirebaseMessaging.instance.onTokenRefresh.listen((_) => _registerFcmToken());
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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Cold-start from notification tap — wait for splash to finish navigating
    if (_pendingNotificationData != null) {
      Future.delayed(const Duration(milliseconds: 3500), () {
        if (_pendingNotificationData != null) {
          _showBookingModal(_pendingNotificationData!);
          _pendingNotificationData = null;
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // App came to foreground — check for missed bookings
      DriverSocketService.instance.checkPendingBookings();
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
// BOOKING MODAL PAGE
// ─────────────────────────────────────────────────────────────────────────────
class _BookingModalPage extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _BookingModalPage({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_BookingModalPage> createState() => _BookingModalPageState();
}

class _BookingModalPageState extends State<_BookingModalPage>
    with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _countdownCtrl;
  int _countdown = 30;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _countdownCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 30));
    _countdownCtrl.forward();
    _countdownCtrl.addListener(() {
      final rem = 30 - (_countdownCtrl.value * 30).floor();
      if (mounted && rem != _countdown) {
        setState(() => _countdown = rem);
        if (rem <= 0 && !_dismissed) _dismiss(accept: false);
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _countdownCtrl.dispose();
    super.dispose();
  }

  void _dismiss({required bool accept}) {
    if (_dismissed) return;
    _dismissed = true;
    if (accept) widget.onAccept(); else widget.onReject();
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(widget.data['price']?.toString() ?? '0') ?? 0.0;
    final pack  = widget.data['pack_name']?.toString() ?? 'GoWash';
    final veh   = widget.data['vehicle_type']?.toString() ?? 'Véhicule';
    final rawId = widget.data['bookingId']?.toString() ?? '';
    final shortId = rawId.length >= 8 ? rawId.substring(0, 8).toUpperCase() : rawId.toUpperCase();

    return Scaffold(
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
                colors: [Color(0xFF0A1628), Color(0xFF0D1F3C), Color(0xFF071018)],
              ),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 40, offset: const Offset(0, -8))
              ],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 44, height: 4,
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(height: 16),

                  // Urgent badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF00E5B0), Color(0xFF00A878)]),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Text('NOUVELLE COMMANDE',
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11, letterSpacing: 1.2)),
                    ]),
                  ),
                  const SizedBox(height: 18),

                  // Header
                  Row(children: [
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (_, __) => Container(
                        width: 60, height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                          boxShadow: [BoxShadow(
                            color: const Color(0xFF00C07F).withOpacity(0.25 + 0.25 * _pulseCtrl.value),
                            blurRadius: 18 + 14 * _pulseCtrl.value, spreadRadius: 2,
                          )],
                        ),
                        child: const Icon(Icons.local_car_wash_rounded, color: Colors.white, size: 28),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Mission GoWash',
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: -0.5)),
                      Text('Confirmer maintenant',
                          style: GoogleFonts.inter(color: const Color(0xFF00E5B0), fontSize: 12, fontWeight: FontWeight.w600)),
                    ])),
                    // Countdown ring
                    AnimatedBuilder(
                      animation: _countdownCtrl,
                      builder: (_, __) => SizedBox(
                        width: 56, height: 56,
                        child: Stack(alignment: Alignment.center, children: [
                          CircularProgressIndicator(
                            value: 1 - _countdownCtrl.value,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            valueColor: AlwaysStoppedAnimation(
                                _countdown > 10 ? const Color(0xFF00C07F) : const Color(0xFFFF3D3D)),
                            strokeWidth: 3.5,
                          ),
                          Text('$_countdown',
                              style: GoogleFonts.outfit(
                                color: _countdown > 10 ? Colors.white : const Color(0xFFFF3D3D),
                                fontWeight: FontWeight.w900, fontSize: 17)),
                        ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // Details row
                  Row(children: [
                    Flexible(child: _chip(Icons.directions_car_rounded, veh)),
                    const SizedBox(width: 8),
                    Flexible(child: _chip(Icons.cleaning_services_rounded, pack)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: const Color(0xFF00C07F).withOpacity(0.35), blurRadius: 14)],
                      ),
                      child: Text('${price.toStringAsFixed(0)} MAD',
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20)),
                    ),
                  ]),

                  if (shortId.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Align(alignment: Alignment.centerLeft,
                        child: Text('#$shortId', style: GoogleFonts.inter(color: Colors.white24, fontSize: 11))),
                  ],
                  const SizedBox(height: 22),

                  // Action buttons
                  Row(children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _dismiss(accept: false),
                        child: Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.07),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white.withOpacity(0.12)),
                          ),
                          alignment: Alignment.center,
                          child: Text('Refuser',
                              style: GoogleFonts.outfit(color: Colors.white54, fontWeight: FontWeight.w700, fontSize: 16)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: GestureDetector(
                        onTap: () => _dismiss(accept: true),
                        child: Container(
                          height: 56,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [BoxShadow(color: const Color(0xFF00C07F).withOpacity(0.45), blurRadius: 18, offset: const Offset(0, 7))],
                          ),
                          alignment: Alignment.center,
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Icon(Icons.check_rounded, color: Colors.white, size: 22),
                            const SizedBox(width: 8),
                            Text('Accepter',
                                style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                          ]),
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
      Flexible(child: Text(label,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600))),
    ]),
  );
}
