import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/features/navigation/main_shell.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:driver_app/features/profile/profile_screen.dart';

class DriverMenuScreen extends StatefulWidget {
  const DriverMenuScreen({super.key});
  @override
  State<DriverMenuScreen> createState() => _DriverMenuScreenState();
}

class _DriverMenuScreenState extends State<DriverMenuScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late List<Animation<double>> _cardAnims;

  String get _driverId => DriverStore.instance.driverId ?? '';

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _cardAnims = List.generate(4, (i) {
      final start = 0.1 + i * 0.15;
      final end = (start + 0.4).clamp(0.0, 1.0);
      return CurvedAnimation(
        parent: _ctrl,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );
    });
    _ctrl.forward();

    // Connect socket — modal is handled globally in main.dart
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DriverSocketService.instance.connectDashboard(_driverId);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _navigate(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => screen,
        transitionsBuilder: (_, a, __, c) => FadeTransition(
          opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
            child: c,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final menuItems = [
      _MenuCardData(
        image: 'assets/images/missions.png',
        onTap: () => _navigate(context, const MainShell()),
      ),
      _MenuCardData(
        image: 'assets/images/historiques.png',
        onTap: () => _navigate(context, const HistoryScreen()),
      ),
      _MenuCardData(
        image: 'assets/images/rechargesolde.png',
        onTap: () => _navigate(context, const WalletScreen()),
      ),
      _MenuCardData(
        image: 'assets/images/profil.png',
        onTap: () => _navigate(context, const ProfileScreen()),
      ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              // ── Header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                child: Row(
                  children: [
                    // Logo
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: AppColors.gradientPrimary,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withOpacity(0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(3),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.asset(AppAssets.logo, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bonjour, ${DriverStore.instance.driverName ?? ''} 👋',
                            style: GoogleFonts.outfit(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Choisissez une section',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Online badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.success.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.success.withOpacity(0.6),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Actif',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // ── Cards list ──
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  physics: const BouncingScrollPhysics(),
                  itemCount: menuItems.length,
                  itemBuilder: (context, index) {
                    final item = menuItems[index];
                    return AnimatedBuilder(
                      animation: _cardAnims[index],
                      builder: (context, child) {
                        return Transform.translate(
                          offset: Offset(
                            0,
                            24 * (1 - _cardAnims[index].value),
                          ),
                          child: Opacity(
                            opacity: _cardAnims[index].value,
                            child: child,
                          ),
                        );
                      },
                      child: _MenuCard(data: item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuCardData {
  final String image;
  final VoidCallback onTap;
  const _MenuCardData({required this.image, required this.onTap});
}

class _MenuCard extends StatefulWidget {
  final _MenuCardData data;
  const _MenuCard({super.key, required this.data});
  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _tapCtrl;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _tapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _tapCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _tapCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ScaleTransition(
        scale: _scaleAnim,
        child: GestureDetector(
          onTapDown: (_) => _tapCtrl.forward(),
          onTapUp: (_) {
            _tapCtrl.reverse();
            widget.data.onTap();
          },
          onTapCancel: () => _tapCtrl.reverse(),
          child: Container(
            height: 195,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: AppColors.text.withOpacity(0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                widget.data.image,
                fit: BoxFit.cover,
                width: double.infinity,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Premium Booking Offer Sheet ─────────────────────────────────────────
class _BookingOfferSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _BookingOfferSheet({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_BookingOfferSheet> createState() => _BookingOfferSheetState();
}

class _BookingOfferSheetState extends State<_BookingOfferSheet> with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  late AnimationController _countdownCtrl;
  int _countdown = 30;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _slideCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();
    _countdownCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 30));
    _countdownCtrl.forward();
    _countdownCtrl.addListener(() {
      final rem = 30 - (_countdownCtrl.value * 30).floor();
      if (mounted && rem != _countdown) {
        setState(() => _countdown = rem);
        if (rem <= 0) widget.onReject();
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _slideCtrl.dispose();
    _countdownCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(widget.data['price']?.toString() ?? '0') ?? 0.0;
    final pack = widget.data['pack_name']?.toString() ?? 'GoWash';
    final vehicle = widget.data['vehicle_type']?.toString() ?? 'Véhicule';
    final rawId = widget.data['bookingId']?.toString() ?? '';
    final shortId = rawId.length >= 8 ? rawId.substring(0, 8).toUpperCase() : rawId.toUpperCase();

    return SlideTransition(
      position: _slideAnim,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF0D1830), Color(0xFF111E35), Color(0xFF091220)],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Handle
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(2)),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Row(children: [
                  AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, __) => Container(
                      width: 52, height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const RadialGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                        boxShadow: [BoxShadow(
                          color: const Color(0xFF00C07F).withOpacity(0.3 + 0.2 * _pulseCtrl.value),
                          blurRadius: 20 + 10 * _pulseCtrl.value, spreadRadius: 2)],
                      ),
                      child: const Icon(Icons.local_car_wash_rounded, color: Colors.white, size: 26),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Nouvelle Mission', style: GoogleFonts.outfit(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: -0.5)),
                    Text('Admin vous a assigné une commande GoWash', style: GoogleFonts.inter(
                      color: const Color(0xFF00E5B0), fontSize: 11, fontWeight: FontWeight.w600)),
                  ])),
                  // Countdown ring
                  AnimatedBuilder(
                    animation: _countdownCtrl,
                    builder: (_, __) => SizedBox(
                      width: 52, height: 52,
                      child: Stack(alignment: Alignment.center, children: [
                        CircularProgressIndicator(
                          value: 1 - _countdownCtrl.value,
                          backgroundColor: Colors.white.withOpacity(0.08),
                          valueColor: AlwaysStoppedAnimation(
                            _countdown > 10 ? const Color(0xFF00C07F) : const Color(0xFFFF5252)),
                          strokeWidth: 3),
                        Text('$_countdown', style: GoogleFonts.outfit(
                          color: _countdown > 10 ? Colors.white : const Color(0xFFFF5252),
                          fontWeight: FontWeight.w900, fontSize: 16)),
                      ]),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              // Details
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  _chip(Icons.directions_car_rounded, vehicle),
                  const SizedBox(width: 8),
                  _chip(Icons.cleaning_services_rounded, pack),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF00E5B0), Color(0xFF00C07F)]),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: const Color(0xFF00C07F).withOpacity(0.3), blurRadius: 12)],
                    ),
                    child: Text('${price.toStringAsFixed(0)} MAD', style: GoogleFonts.outfit(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                ]),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(alignment: Alignment.centerLeft,
                  child: Text('#$shortId', style: GoogleFonts.inter(color: Colors.white30, fontSize: 11))),
              ),
              const SizedBox(height: 20),
              // Buttons
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onReject,
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withOpacity(0.1))),
                        alignment: Alignment.center,
                        child: Text('Refuser', style: GoogleFonts.outfit(
                          color: Colors.white54, fontWeight: FontWeight.w700, fontSize: 16)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: GestureDetector(
                      onTap: widget.onAccept,
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [BoxShadow(
                            color: const Color(0xFF00C07F).withOpacity(0.4),
                            blurRadius: 16, offset: const Offset(0, 6))]),
                        alignment: Alignment.center,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text('Accepter', style: GoogleFonts.outfit(
                            color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                        ]),
                      ),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.08))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: Colors.white54, size: 14),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.inter(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
