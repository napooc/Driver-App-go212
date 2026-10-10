import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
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
      const storage = FlutterSecureStorage(
        // Android Keystore options — prevent lock-on-boot failures
        aOptions: AndroidOptions(encryptedSharedPreferences: true),
      );

      // Retry read up to 3 times — Android Keystore can fail on first-boot-unlock
      String? token;
      for (int i = 0; i < 3; i++) {
        try {
          token = await storage.read(key: 'access_token');
          break;
        } catch (_) {
          await Future.delayed(const Duration(milliseconds: 300));
        }
      }

      // No token stored — first time ever, must log in
      if (token == null || token.isEmpty) {
        _goLogin();
        return;
      }

      // Decode JWT locally (never trust unverified — server re-checks on every request)
      final user = _decodeJwtPayload(token);
      if (user == null) {
        // Corrupt token — clear and re-login
        await storage.delete(key: 'access_token');
        _goLogin();
        return;
      }

      // Role must be driver
      final role = user['role']?.toString() ?? '';
      if (role != 'driver') {
        _goLogin();
        return;
      }

      final driverId = user['sub']?.toString() ?? '';
      final phone    = user['phone']?.toString() ?? '';
      final name     = user['name']?.toString() ?? 'Driver GO212';

      if (driverId.isEmpty) {
        _goLogin();
        return;
      }

      // ── Token expiry: try silent refresh but NEVER kick driver out on network errors ──
      final exp = user['exp'];
      if (exp != null) {
        final expiry = DateTime.fromMillisecondsSinceEpoch((exp as int) * 1000);
        final isExpired = expiry.isBefore(DateTime.now());

        if (isExpired) {
          final refresh = await storage.read(key: 'refresh_token');

          if (refresh == null || refresh.isEmpty) {
            // No refresh token at all → must re-login (token truly dead)
            await storage.delete(key: 'access_token');
            _goLogin();
            return;
          }

          try {
            final refreshRes = await http.post(
              Uri.parse('${AppConfig.baseUrl}/api/v1/auth/refresh'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refresh_token': refresh}),
            ).timeout(const Duration(seconds: 5));

            if (refreshRes.statusCode == 200) {
              // ✅ Got new token — save it
              final rData = jsonDecode(refreshRes.body);
              final newToken = rData['data']?['access_token'] as String?;
              final newRefresh = rData['data']?['refresh_token'] as String?;
              if (newToken != null) {
                await storage.write(key: 'access_token', value: newToken);
              }
              if (newRefresh != null) {
                await storage.write(key: 'refresh_token', value: newRefresh);
              }
            } else if (refreshRes.statusCode == 401 || refreshRes.statusCode == 403) {
              // ❌ Backend explicitly rejected token → clear and re-login
              await storage.delete(key: 'access_token');
              await storage.delete(key: 'refresh_token');
              if (mounted) _goLogin();
              return;
            }
            // Any other status (5xx, 429, etc.) → keep driver in, API will handle later
          } catch (_) {
            // ⚠️ Network offline or timeout → KEEP DRIVER LOGGED IN
            // The backend will return 401 on the first actual API request if truly invalid
            // Kicking the driver out here would be wrong and extremely poor UX
          }
        }
      }

      // ── Restore driver state from JWT claims ──
      DriverStore.instance.setDriverInfo(
        id: driverId, name: name, phone: phone,
      );

      // ── Connect socket — ignore all failures ──
      try {
        await DriverSocketService.instance
            .connectDashboard(driverId)
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Socket offline at startup is fine — reconnects automatically
      }

      if (!mounted) return;
      _goHome();

    } catch (e) {
      // ── Last resort: keep driver in if we have any token ──
      // Never send driver to login screen due to an unexpected exception
      try {
        final storage = AppStorage.instance;
        final t = await storage.read(key: 'access_token');
        if (t != null && t.isNotEmpty) {
          final user = _decodeJwtPayload(t);
          if (user != null) {
            DriverStore.instance.setDriverInfo(
              id: user['sub']?.toString() ?? '',
              name: user['name']?.toString() ?? 'Driver',
              phone: user['phone']?.toString() ?? '',
            );
          }
          if (mounted) _goHome();
          return;
        }
      } catch (_) {}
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
      pageBuilder: (_, __, ___) => const MainShell(),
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
