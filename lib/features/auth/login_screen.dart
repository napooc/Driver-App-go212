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
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:math' as math;
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true, _loading = false, _remember = true;
  late AnimationController _animCtrl;
  late Animation<double> _fade;
  late Animation<Offset> _slideCard;

  static final _storage = AppStorage.instance;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut).drive(Tween(begin: 0.0, end: 1.0));
    _slideCard = CurvedAnimation(parent: _animCtrl, curve: const Interval(0.2, 1.0, curve: Curves.easeOutCubic))
        .drive(Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero));
    _animCtrl.forward();
    _loadSavedCredentials(); // ← auto-fill saved phone + password
  }

  // ── Load saved credentials ──────────────────────────────────────
  Future<void> _loadSavedCredentials() async {
    try {
      final savedPhone    = await _storage.read(key: 'saved_phone');
      final savedPassword = await _storage.read(key: 'saved_password');
      final savedRemember = await _storage.read(key: 'saved_remember');
      final remember = savedRemember != 'false'; // default true

      if (savedPhone != null && savedPassword != null && remember) {
        if (!mounted) return;
        setState(() {
          _userCtrl.text = savedPhone;
          _passCtrl.text = savedPassword;
          _remember = true;
        });
      } else {
        if (!mounted) return;
        setState(() => _remember = remember);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Load credentials error: $e');
    }
  }

  @override
  void dispose() { _animCtrl.dispose(); _userCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final baseUrl = AppConfig.baseUrl;
      final res = await http.post(
        Uri.parse('$baseUrl/api/v1/auth/driver/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': _userCtrl.text.trim(),
          'password': _passCtrl.text,
        }),
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'];
        
        await _storage.write(key: 'access_token', value: data['access_token']);
        await _storage.write(key: 'refresh_token', value: data['refresh_token'] ?? '');

        // ── Save or clear credentials based on checkbox ─────────
        if (_remember) {
          await _storage.write(key: 'saved_phone',    value: _userCtrl.text.trim());
          await _storage.write(key: 'saved_password', value: _passCtrl.text);
          await _storage.write(key: 'saved_remember', value: 'true');
        } else {
          await _storage.delete(key: 'saved_phone');
          await _storage.delete(key: 'saved_password');
          await _storage.write(key: 'saved_remember', value: 'false');
        }
        
        // Update store
        final user = data['user'];
        DriverStore.instance.setDriverInfo(
          id: user['id'],
          name: user['name'] ?? 'Driver',
          phone: user['phone'],
        );

        // Request GPS permission immediately on first login
        await DriverSocketService.instance.requestLocationPermission();

        // ── CRITICAL: Connect socket IMMEDIATELY after login ──
        await DriverSocketService.instance.connectDashboard(user['id'].toString());

        if (!mounted) return;
        Navigator.of(context).pushReplacement(PageRouteBuilder(
          pageBuilder: (_, __, ___) => const MainShell(),
          transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
          transitionDuration: const Duration(milliseconds: 500),
        ));
      } else {
        final err = jsonDecode(res.body)['message'] ?? 'Erreur de connexion';
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      String userMsg;
      if (msg.contains('Failed host lookup') || msg.contains('No address associated') || msg.contains('SocketException')) {
        userMsg = '📵 Pas de connexion internet. Activez le WiFi ou les données mobiles.';
      } else if (msg.contains('TimeoutException') || msg.contains('timed out')) {
        userMsg = '⏱ Le serveur met trop de temps à répondre. Réessayez.';
      } else if (msg.contains('Connection refused') || msg.contains('Connection reset')) {
        userMsg = '🔴 Serveur indisponible. Réessayez dans quelques instants.';
      } else {
        userMsg = 'Erreur de réseau. Vérifiez votre connexion internet.';
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userMsg),
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            // ── Full background gradient ──
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [Color(0xFF003D1C), Color(0xFF005225), Color(0xFF007832)],
                ),
              ),
            ),
            // ── Decorative zellige top corner ──
            Positioned(
              top: -60, right: -60,
              child: CustomPaint(
                painter: _ZelligePanelPainter(color: Colors.white.withOpacity(0.07)),
                size: Size(size.width * 0.65, size.width * 0.65),
              ),
            ),

            // ── Content ──
            SafeArea(
              child: Column(
                children: [
                  // ── Top logo area ──
                  FadeTransition(
                    opacity: _fade,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Image.asset(
                        'assets/images/logo2.png',
                        height: 140,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),

                  // ── Login Card ──
                  Expanded(
                    child: SlideTransition(
                      position: _slideCard,
                      child: FadeTransition(
                        opacity: _fade,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceWarm,
                            borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
                          ),
                          child: SingleChildScrollView(
                            child: Form(
                              key: _formKey,
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                // Handle
                                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),
                                const SizedBox(height: 24),
                                Text('Bienvenue !', style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.text)),
                                Text('Connectez-vous pour prendre la route', style: GoogleFonts.inter(fontSize: 14, color: AppColors.textSecondary)),
                                const SizedBox(height: 32),

                                // Username
                                _buildLabel('Téléphone'),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _userCtrl, textInputAction: TextInputAction.next,
                                  style: GoogleFonts.inter(fontWeight: FontWeight.w500, color: AppColors.text),
                                  decoration: InputDecoration(
                                    hintText: '+212600000000',
                                    prefixIcon: const Icon(Icons.phone_outlined, color: AppColors.primary, size: 22),
                                  ),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'Requis' : null,
                                ),
                                const SizedBox(height: 18),

                                // Password
                                _buildLabel('Mot de passe'),
                                const SizedBox(height: 8),
                                TextFormField(
                                  controller: _passCtrl, obscureText: _obscure, textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _login(),
                                  style: GoogleFonts.inter(fontWeight: FontWeight.w500, color: AppColors.text),
                                  decoration: InputDecoration(
                                    hintText: '••••••••',
                                    prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 22),
                                    suffixIcon: IconButton(
                                      icon: Icon(_obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: AppColors.textHint, size: 20),
                                      onPressed: () => setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'Requis' : null,
                                ),
                                const SizedBox(height: 14),

                                // Remember + forgot
                                Row(children: [
                                  GestureDetector(
                                    onTap: () => setState(() => _remember = !_remember),
                                    child: Row(children: [
                                      AnimatedContainer(
                                        duration: const Duration(milliseconds: 200),
                                        width: 22, height: 22,
                                        decoration: BoxDecoration(
                                          color: _remember ? AppColors.primary : Colors.transparent,
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: _remember ? AppColors.primary : AppColors.divider, width: 2),
                                        ),
                                        child: _remember ? const Icon(Icons.check_rounded, color: Colors.white, size: 14) : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Text('Se souvenir', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
                                    ]),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                      content: const Text('Contactez votre admin GO212'),
                                      backgroundColor: AppColors.primary,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    )),
                                    child: Text('Mot de passe oublié ?', style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
                                  ),
                                ]),
                                const SizedBox(height: 32),

                                // Login Button
                                SizedBox(
                                  width: double.infinity, height: 58,
                                  child: ElevatedButton(
                                    onPressed: _loading ? null : _login,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      disabledBackgroundColor: AppColors.primary.withOpacity(0.6),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                                      elevation: 6,
                                      shadowColor: AppColors.primary.withOpacity(0.4),
                                    ),
                                    child: _loading
                                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                                        : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                            Text('Se connecter', style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
                                            const SizedBox(width: 10),
                                            Container(width: 32, height: 32, decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(10)),
                                              child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18)),
                                          ]),
                                  ),
                                ),
                                const SizedBox(height: 24),

                                // Status badge
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: AppColors.success.withOpacity(0.08),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: AppColors.success.withOpacity(0.2)),
                                    ),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Container(width: 8, height: 8, decoration: BoxDecoration(color: AppColors.success, shape: BoxShape.circle,
                                        boxShadow: [BoxShadow(color: AppColors.success, blurRadius: 6)])),
                                      const SizedBox(width: 8),
                                      Text('Compte actif · Prêt à conduire', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.success)),
                                    ]),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Center(child: Text('v1.0.0 · GO212 Driver', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint))),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String t) => Text(t, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary, letterSpacing: 0.3));
}

// ── Zellige panel painter ──
class _ZelligePanelPainter extends CustomPainter {
  final Color color;
  _ZelligePanelPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.2;
    final cx = size.width / 2; final cy = size.height / 2;
    for (int ring = 1; ring <= 6; ring++) {
      final r = size.width * 0.07 * ring;
      final path = Path();
      for (int i = 0; i <= 12; i++) {
        final a = i * math.pi * 2 / 12;
        final aM = (i + 0.5) * math.pi * 2 / 12;
        final rI = r * 0.72;
        final outer = Offset(cx + math.cos(a) * r, cy + math.sin(a) * r);
        final inner = Offset(cx + math.cos(aM) * rI, cy + math.sin(aM) * rI);
        if (i == 0) path.moveTo(outer.dx, outer.dy);
        path.lineTo(inner.dx, inner.dy);
        path.lineTo(cx + math.cos((i + 1) * math.pi * 2 / 12) * r, cy + math.sin((i + 1) * math.pi * 2 / 12) * r);
      }
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ZelligePanelPainter old) => old.color != color;
}
