import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/dashboard/dashboard_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/profile/profile_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with SingleTickerProviderStateMixin {
  int _idx = 0;
  late AnimationController _lineCtrl;
  final _socket = DriverSocketService.instance;

  String get _driverId => DriverStore.instance.driverId ?? '';

  final _screens = const [
    DashboardScreen(),
    HistoryScreen(),
    WalletScreen(),
    ProfileScreen(),
  ];

  final _navItems = const [
    _NavDef(Icons.map_rounded, Icons.map_rounded, 'Carte'),
    _NavDef(Icons.history_rounded, Icons.history_rounded, 'Historique'),
    _NavDef(Icons.account_balance_wallet_rounded, Icons.account_balance_wallet_outlined, 'Wallet'),
    _NavDef(Icons.person_rounded, Icons.person_outline_rounded, 'Profil'),
  ];

  @override
  void initState() {
    super.initState();
    _lineCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300));
    _lineCtrl.forward();

    // ── Global booking handler is registered in main.dart ──
    // main_shell just ensures socket stays connected
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _socket.connectDashboard(_driverId);
    });
  }

  @override
  void dispose() {
    _lineCtrl.dispose();
    super.dispose();
  }

  void _showGlobalBookingModal(Map<String, dynamic> data) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MissionOfferSheet(
        data: data,
        onAccept: () {
          Navigator.pop(ctx);
          _acceptMission(data);
        },
        onReject: () {
          Navigator.pop(ctx);
          _rejectMission(data);
        },
      ),
    );
  }

  Future<void> _rejectMission(Map<String, dynamic> data) async {
    final bookingId = data['bookingId'] as String?;
    if (bookingId == null) return;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      await http.post(
        Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$bookingId/unassign'),
        headers: {'Authorization': 'Bearer $token'},
      );
    } catch (e) {
      debugPrint('Failed to reject mission: $e');
    }
  }

  Future<void> _acceptMission(Map<String, dynamic> data) async {
    final bookingId = data['bookingId'] as String? ?? 'unknown';
    final price = double.tryParse(data['price']?.toString() ?? '0') ?? 0.0;

    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      await http.patch(
        Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$bookingId/status'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: jsonEncode({'status': 'accepted'}),
      );
    } catch (e) {
      debugPrint('Failed to accept mission: $e');
    }

    final newMission = Mission(
      id: bookingId,
      service: ServiceType.goWash,
      clientName: data['client_name']?.toString() ?? 'Client GoWash',
      clientPhone: data['client_phone']?.toString() ?? '+212600000000',
      pickupAddress: 'Pack ${data['pack_name'] ?? 'Basic'}',
      destinationAddress: 'Sur place · Casablanca',
      scheduledTime: DateTime.now(),
      price: price,
      distance: 2.5,
      estimatedMinutes: 5,
      status: MissionStatus.active,
      currentStep: DeliveryStep.accepted,
    );

    DriverStore.instance.addMission(newMission);

    if (!mounted) return;

    // Emit accepted status via socket too
    _socket.sendStatus(bookingId, 'accepted');

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: newMission)),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _idx, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: AppColors.text.withOpacity(0.07),
              blurRadius: 24, offset: const Offset(0, -4)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // ── Nav items ──
                ...List.generate(_navItems.length, (i) {
                  final def = _navItems[i];
                  final isActive = _idx == i;
                  return GestureDetector(
                    onTap: () => setState(() => _idx = i),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.symmetric(
                        horizontal: isActive ? 16 : 10, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: isActive ? AppColors.gradientPrimary : null,
                        color: isActive ? null : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: isActive ? [BoxShadow(
                          color: AppColors.primary.withOpacity(0.25),
                          blurRadius: 12, offset: const Offset(0, 4))] : null,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(
                          isActive ? def.activeIcon : def.icon,
                          size: 22,
                          color: isActive ? Colors.white : AppColors.textHint),
                        if (isActive) ...[
                          const SizedBox(width: 7),
                          Text(def.label, style: GoogleFonts.outfit(
                            fontSize: 12, fontWeight: FontWeight.w700,
                            color: Colors.white)),
                        ],
                      ]),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Mission offer sheet — shown on any tab ──────────────────────
class _MissionOfferSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _MissionOfferSheet({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_MissionOfferSheet> createState() => _MissionOfferSheetState();
}

class _MissionOfferSheetState extends State<_MissionOfferSheet> with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  late AnimationController _countdownCtrl;
  int _countdown = 30;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _slideCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();

    _countdownCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 30));
    _countdownCtrl.forward();
    _countdownCtrl.addListener(() {
      final remaining = 30 - (_countdownCtrl.value * 30).floor();
      if (mounted && remaining != _countdown) {
        setState(() => _countdown = remaining);
        if (remaining <= 0) widget.onReject();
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
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 24),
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
                      gradient: const RadialGradient(
                        colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                      boxShadow: [BoxShadow(
                        color: const Color(0xFF00C07F).withOpacity(0.3 + 0.2 * _pulseCtrl.value),
                        blurRadius: 20 + 10 * _pulseCtrl.value, spreadRadius: 2)],
                    ),
                    child: const Icon(Icons.local_car_wash_rounded,
                      color: Colors.white, size: 26),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Nouvelle Mission', style: GoogleFonts.outfit(
                    color: Colors.white, fontWeight: FontWeight.w900,
                    fontSize: 20, letterSpacing: -0.5)),
                  Text('GoWash · Confirmation requise', style: GoogleFonts.inter(
                    color: const Color(0xFF00E5B0), fontSize: 12, fontWeight: FontWeight.w600)),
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
                          _countdown > 10
                              ? const Color(0xFF00C07F)
                              : const Color(0xFFFF5252)),
                        strokeWidth: 3,
                      ),
                      Text('$_countdown', style: GoogleFonts.outfit(
                        color: _countdown > 10 ? Colors.white : const Color(0xFFFF5252),
                        fontWeight: FontWeight.w900, fontSize: 16)),
                    ]),
                  ),
                ),
              ]),
            ),

            const SizedBox(height: 20),

            // Details row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                _detailChip(Icons.directions_car_rounded, vehicle),
                const SizedBox(width: 8),
                _detailChip(Icons.cleaning_services_rounded, pack),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF00E5B0), Color(0xFF00C07F)]),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(
                      color: const Color(0xFF00C07F).withOpacity(0.3),
                      blurRadius: 12)],
                  ),
                  child: Text(
                    '${price.toStringAsFixed(0)} MAD',
                    style: GoogleFonts.outfit(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                ),
              ]),
            ),

            const SizedBox(height: 8),

            // Booking ID
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(children: [
                Text('#$shortId', style: GoogleFonts.inter(
                  color: Colors.white38, fontSize: 12)),
              ]),
            ),

            const SizedBox(height: 24),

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
                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                      ),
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
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [BoxShadow(
                          color: const Color(0xFF00C07F).withOpacity(0.4),
                          blurRadius: 16, offset: const Offset(0, 6))],
                      ),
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

          ]),
        ),
      ),
    );
  }

  Widget _detailChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: Colors.white54, size: 14),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.inter(
          color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _NavDef {
  final IconData activeIcon, icon;
  final String label;
  const _NavDef(this.activeIcon, this.icon, this.label);
}
