import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/config/app_config.dart';
import 'dart:convert';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _mainCtrl;
  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    _mainCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))
      ..forward();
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
      final phone = user['phone']?.toString() ?? '';
      final name = user['name']?.toString() ?? 'Driver GO212';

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
            final refreshRes = await http
                .post(
                  Uri.parse('${AppConfig.baseUrl}/api/v1/auth/refresh'),
                  headers: {'Content-Type': 'application/json'},
                  body: jsonEncode({'refresh_token': refresh}),
                )
                .timeout(const Duration(seconds: 5));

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
        id: driverId,
        name: name,
        phone: phone,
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
        const storage = AppStorage.instance;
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

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
            child: FadeTransition(
                opacity: _mainCtrl,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/images/go212.png', width: 160, semanticLabel: 'GO212'),
                  const SizedBox(height: 12),
                  Text('Driver', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 28),
                  const SizedBox(width: 80, child: LinearProgressIndicator(minHeight: 2))
                ]))));
  }
}
