import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:driver_app/core/config/app_config.dart';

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

  static const _storage = AppStorage.instance;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _fade = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut)
        .drive(Tween(begin: 0.0, end: 1.0));
    _slideCard = CurvedAnimation(
            parent: _animCtrl, curve: const Interval(0.2, 1.0, curve: Curves.easeOutCubic))
        .drive(Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero));
    _animCtrl.forward();
    _loadSavedCredentials(); // ← auto-fill saved phone + password
  }

  // ── Load saved credentials ──────────────────────────────────────
  Future<void> _loadSavedCredentials() async {
    try {
      final savedPhone = await _storage.read(key: 'saved_phone');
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
  void dispose() {
    _animCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final baseUrl = AppConfig.baseUrl;
      final res = await http
          .post(
            Uri.parse('$baseUrl/api/v1/auth/driver/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'phone': _userCtrl.text.trim(),
              'password': _passCtrl.text,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'];

        await _storage.write(key: 'access_token', value: data['access_token']);
        await _storage.write(key: 'refresh_token', value: data['refresh_token'] ?? '');

        // ── Save or clear credentials based on checkbox ─────────
        if (_remember) {
          await _storage.write(key: 'saved_phone', value: _userCtrl.text.trim());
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      String userMsg;
      if (msg.contains('Failed host lookup') ||
          msg.contains('No address associated') ||
          msg.contains('SocketException')) {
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
    return Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: FadeTransition(
                            opacity: _fade,
                            child: SlideTransition(
                                position: _slideCard,
                                child: Form(
                                    key: _formKey,
                                    child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Center(
                                              child: Image.asset('assets/images/go212.png',
                                                  width: 132,
                                                  height: 72,
                                                  fit: BoxFit.contain,
                                                  semanticLabel: 'GO212')),
                                          const SizedBox(height: 32),
                                          Text('Espace chauffeur',
                                              style: Theme.of(context).textTheme.displayMedium),
                                          const SizedBox(height: 6),
                                          const Text('Connectez-vous pour accéder à vos missions.',
                                              style: TextStyle(color: AppColors.textSecondary)),
                                          const SizedBox(height: 28),
                                          TextFormField(
                                              controller: _userCtrl,
                                              keyboardType: TextInputType.phone,
                                              textInputAction: TextInputAction.next,
                                              autofillHints: const [AutofillHints.telephoneNumber],
                                              decoration: const InputDecoration(
                                                  labelText: 'Téléphone',
                                                  prefixIcon: Icon(Icons.phone_outlined)),
                                              validator: (v) => v == null || v.trim().isEmpty
                                                  ? 'Téléphone requis'
                                                  : null),
                                          const SizedBox(height: 16),
                                          TextFormField(
                                              controller: _passCtrl,
                                              obscureText: _obscure,
                                              textInputAction: TextInputAction.done,
                                              onFieldSubmitted: (_) {
                                                if (!_loading) _login();
                                              },
                                              autofillHints: const [AutofillHints.password],
                                              decoration: InputDecoration(
                                                  labelText: 'Mot de passe',
                                                  prefixIcon: const Icon(Icons.lock_outline),
                                                  suffixIcon: IconButton(
                                                      tooltip: _obscure ? 'Afficher' : 'Masquer',
                                                      onPressed: () =>
                                                          setState(() => _obscure = !_obscure),
                                                      icon: Icon(_obscure
                                                          ? Icons.visibility_outlined
                                                          : Icons.visibility_off_outlined))),
                                              validator: (v) => v == null || v.trim().isEmpty
                                                  ? 'Mot de passe requis'
                                                  : null),
                                          const SizedBox(height: 8),
                                          Wrap(
                                              alignment: WrapAlignment.spaceBetween,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: [
                                                Row(mainAxisSize: MainAxisSize.min, children: [
                                                  Checkbox(
                                                      value: _remember,
                                                      semanticLabel: 'Se souvenir',
                                                      onChanged: (v) =>
                                                          setState(() => _remember = v ?? false)),
                                                  GestureDetector(
                                                      onTap: () =>
                                                          setState(() => _remember = !_remember),
                                                      child: const Text('Se souvenir'))
                                                ]),
                                                TextButton(
                                                    onPressed: () => ScaffoldMessenger.of(context)
                                                        .showSnackBar(const SnackBar(
                                                            content: Text(
                                                                'Contactez votre admin GO212'))),
                                                    child: const Text('Mot de passe oublié ?'))
                                              ]),
                                          const SizedBox(height: 18),
                                          PrimaryButton(
                                              label: 'Se connecter',
                                              onPressed: _login,
                                              isLoading: _loading)
                                        ])))))))));
  }
}
