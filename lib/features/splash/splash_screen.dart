import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/menu/driver_menu_screen.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/config/app_config.dart';
import 'dart:convert';
import 'dart:math' as math;

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _mainCtrl;
  late AnimationController _rotateCtrl;
  late Animation<double> _logoScale, _logoFade, _glowPulse, _textFade;
  late Animation<Offset> _sloganSlide;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

    _mainCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2000));
    _rotateCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 20))
          ..repeat();

    _logoScale =
        CurvedAnimation(parent: _mainCtrl, curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack))
            .drive(Tween<double>(begin: 0.3, end: 1.0));
    _logoFade =
        CurvedAnimation(parent: _mainCtrl, curve: const Interval(0.0, 0.45, curve: Curves.easeOut))
            .drive(Tween<double>(begin: 0.0, end: 1.0));
    _glowPulse =
        CurvedAnimation(parent: _mainCtrl, curve: const Interval(0.4, 1.0, curve: Curves.elasticOut))
            .drive(Tween<double>(begin: 0.0, end: 1.0));
    _textFade =
        CurvedAnimation(parent: _mainCtrl, curve: const Interval(0.5, 0.9, curve: Curves.easeIn))
            .drive(Tween<double>(begin: 0.0, end: 1.0));
    _sloganSlide = Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _mainCtrl,
            curve: const Interval(0.6, 1.0, curve: Curves.easeOut)));

    _mainCtrl.forward();

    // Auto-login check runs in parallel with animation
    _checkSessionAndNavigate();
  }


  Future<void> _checkSessionAndNavigate() async {
    await Future.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;

    try {
      const storage = FlutterSecureStorage();
      final token = await storage.read(key: 'access_token');

      if (token == null || token.isEmpty) {
        _goLogin();
        return;
      }

      // Decode JWT locally — no network call needed
      // JWT is: base64(header).base64(payload).signature
      final user = _decodeJwtPayload(token);
      if (user == null) {
        _goLogin();
        return;
      }

      // Check expiry
      final exp = user['exp'];
      if (exp != null) {
        final expiry = DateTime.fromMillisecondsSinceEpoch((exp as int) * 1000);
        if (expiry.isBefore(DateTime.now())) {
          // Try refresh token before giving up
          final refresh = await storage.read(key: 'refresh_token');
          if (refresh == null) { _goLogin(); return; }
          try {
            final refreshRes = await http.post(
              Uri.parse('${AppConfig.baseUrl}/api/v1/auth/refresh'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refresh}),
            ).timeout(const Duration(seconds: 8));
            if (refreshRes.statusCode == 200) {
              final rData = jsonDecode(refreshRes.body);
              final newToken = rData['data']?['access_token'] as String?;
              if (newToken != null) {
                await storage.write(key: 'access_token', value: newToken);
              }
            } else {
              _goLogin(); return;
            }
          } catch (_) {
            // Network offline — still let driver in with old token data
          }
        }
      }

      final driverId = user['sub']?.toString() ?? '';
      final phone    = user['phone']?.toString() ?? '';
      final name     = user['name']?.toString() ?? 'Driver GO212';
      final role     = user['role']?.toString() ?? 'driver';

      if (driverId.isEmpty || role != 'driver') {
        _goLogin();
        return;
      }

      DriverStore.instance.setDriverInfo(
        id: driverId, name: name, phone: phone,
      );

      // Connect socket (will also start polling for pending bookings)
      await DriverSocketService.instance.connectDashboard(driverId);

      if (!mounted) return;
      _goHome();
    } catch (e) {
      // Any error — go to login
      if (mounted) _goLogin();
    }
  }

  /// Decode JWT payload without verifying signature (safe — server verifies)
  Map<String, dynamic>? _decodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final payload = utf8.decode(base64Url.decode(normalized));
      return jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  void _goLogin() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, __, ___) => const LoginScreen(),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
      transitionDuration: const Duration(milliseconds: 500),
    ));
  }

  void _goHome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, __, ___) => const DriverMenuScreen(),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
      transitionDuration: const Duration(milliseconds: 500),
    ));
  }

  @override
  void dispose() {
    _mainCtrl.dispose();
    _rotateCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      body: Stack(
        children: [
          // ── Deep gradient background ──
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF003D1C),
                  Color(0xFF005225),
                  Color(0xFF007832),
                  Color(0xFF003D1C)
                ],
                stops: [0.0, 0.35, 0.65, 1.0],
              ),
            ),
          ),

          // Rotating geometric rings
          Positioned(
            top: -size.width * 0.3,
            right: -size.width * 0.3,
            child: AnimatedBuilder(
              animation: _rotateCtrl,
              builder: (_, __) => Transform.rotate(
                angle: _rotateCtrl.value * 2 * math.pi,
                child: CustomPaint(
                    painter: _ZellijePainter(
                        color: Colors.white.withOpacity(0.05)),
                    size: Size(size.width * 0.9, size.width * 0.9)),
              ),
            ),
          ),
          Positioned(
            bottom: -size.width * 0.4,
            left: -size.width * 0.2,
            child: AnimatedBuilder(
              animation: _rotateCtrl,
              builder: (_, __) => Transform.rotate(
                angle: -_rotateCtrl.value * 2 * math.pi,
                child: CustomPaint(
                    painter: _ZellijePainter(
                        color: AppColors.gold.withOpacity(0.06)),
                    size: Size(size.width * 1.0, size.width * 1.0)),
              ),
            ),
          ),

          // ── Central content ──
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedBuilder(
                  animation: _glowPulse,
                  builder: (_, child) => Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: AppColors.primaryGlow
                                .withOpacity(0.2 * _glowPulse.value),
                            blurRadius: 60,
                            spreadRadius: 20),
                        BoxShadow(
                            color:
                                AppColors.gold.withOpacity(0.1 * _glowPulse.value),
                            blurRadius: 40,
                            spreadRadius: 5),
                      ],
                    ),
                    child: child,
                  ),
                  child: FadeTransition(
                    opacity: _logoFade,
                    child: ScaleTransition(
                      scale: _logoScale,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(38),
                          border: Border.all(
                              color: AppColors.gold.withOpacity(0.4),
                              width: 2.5),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withOpacity(0.3),
                                blurRadius: 25,
                                offset: const Offset(0, 12)),
                            BoxShadow(
                                color:
                                    AppColors.primaryGlow.withOpacity(0.4),
                                blurRadius: 20,
                                spreadRadius: -5),
                          ],
                        ),
                        padding: const EdgeInsets.all(6),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child:
                                Image.asset(AppAssets.logo, fit: BoxFit.cover)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 36),
                FadeTransition(
                  opacity: _textFade,
                  child: Column(children: [
                    Image.asset('assets/images/logo2.png',
                        height: 80, fit: BoxFit.contain),
                    const SizedBox(height: 28),
                    SlideTransition(
                      position: _sloganSlide,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 11),
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: AppColors.gold.withOpacity(0.5),
                              width: 1.5),
                          borderRadius: BorderRadius.circular(30),
                          color: Colors.white.withOpacity(0.06),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                  color: AppColors.primaryGlow,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                        color: AppColors.primaryGlow,
                                        blurRadius: 6)
                                  ])),
                          const SizedBox(width: 10),
                          Text('Roulez. Livrez. Gagnez.',
                              style: GoogleFonts.outfit(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                  letterSpacing: 0.5)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 50),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.gold.withOpacity(0.8),
                          backgroundColor: Colors.white.withOpacity(0.1)),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Zellige geometric pattern painter ──
class _ZellijePainter extends CustomPainter {
  final Color color;
  _ZellijePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final cx = size.width / 2;
    final cy = size.height / 2;
    for (int ring = 1; ring <= 5; ring++) {
      final r = size.width * 0.08 * ring;
      final path = Path();
      for (int i = 0; i < 8; i++) {
        final a = (i * math.pi * 2 / 8) - math.pi / 8;
        final aNext = ((i + 1) * math.pi * 2 / 8) - math.pi / 8;
        final aMid = (a + aNext) / 2;
        final rInner = r * 0.7;
        final outer = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
        final inner =
            Offset(cx + math.cos(aMid) * rInner, cy + math.sin(aMid) * rInner);
        final outerNext =
            Offset(cx + math.cos(aNext) * r, cy + math.sin(aNext) * r);
        if (i == 0) path.moveTo(outer.dx, outer.dy);
        path.lineTo(inner.dx, inner.dy);
        path.lineTo(outerNext.dx, outerNext.dy);
      }
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ZellijePainter old) => old.color != color;
}
