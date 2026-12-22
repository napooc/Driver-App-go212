import 'package:driver_app/core/widgets/offer_countdown.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/features/dashboard/dashboard_screen.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:driver_app/features/profile/profile_screen.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _idx = 0;

  final _socket = DriverSocketService.instance;

  String get _driverId => DriverStore.instance.driverId ?? '';

  bool _available = true;
  List<Widget> get _screens => [
        DashboardScreen(onAvailability: (value) => setState(() => _available = value)),
        const HistoryScreen(),
        const WalletScreen(),
        ProfileScreen(available: _available)
      ];

  @override
  void initState() {
    super.initState();

    // ── Global booking handler is registered in main.dart ──
    // main_shell just ensures socket stays connected
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _socket.connectDashboard(_driverId);
    });
  }

  // Retained for the alternate booking handler. main.dart owns foreground offers.
  // ignore: unused_element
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
      const storage = AppStorage.instance;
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
      const storage = AppStorage.instance;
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
      bottomNavigationBar: DriverNavigation(index: _idx, onSelect: (i) => setState(() => _idx = i)),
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
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  @override
  void initState() {
    super.initState();

    _slideCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();
  }

  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
        position: _slideAnim,
        child: OfferCountdown(
            data: widget.data,
            accept: widget.onAccept,
            reject: widget.onReject));
  }
}

class DriverNavigation extends StatelessWidget {
  const DriverNavigation({super.key, required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;
  static const _navItems = [
    _NavDef(Icons.map_rounded, Icons.map_rounded, 'Carte'),
    _NavDef(Icons.history_rounded, Icons.history_rounded, 'Historique'),
    _NavDef(Icons.account_balance_wallet_rounded, Icons.account_balance_wallet_outlined,
        'Portefeuille'),
    _NavDef(Icons.person_rounded, Icons.person_outline_rounded, 'Profil'),
  ];
  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      child: NavigationBarTheme(
          data: NavigationBarThemeData(
              labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
                  fontSize: MediaQuery.sizeOf(context).width < 350 ? 11 : 12,
                  fontWeight: FontWeight.w600,
                  color: states.contains(WidgetState.selected)
                      ? AppColors.primaryDark
                      : AppColors.textSecondary))),
          child: NavigationBar(
              height: 68,
              elevation: 0,
              backgroundColor: Colors.white,
              indicatorColor: AppColors.softGreen,
              selectedIndex: index,
              onDestinationSelected: onSelect,
              destinations: [
                for (final item in _navItems)
                  NavigationDestination(
                      icon: Icon(item.icon, color: AppColors.textSecondary),
                      selectedIcon: Icon(item.activeIcon, color: AppColors.primary),
                      label: item.label)
              ])));
}

class _NavDef {
  final IconData activeIcon, icon;
  final String label;
  const _NavDef(this.activeIcon, this.icon, this.label);
}
