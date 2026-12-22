import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:driver_app/core/widgets/offer_countdown.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/constants/app_colors.dart';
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

class _DriverMenuScreenState extends State<DriverMenuScreen> {
  String get _driverId => DriverStore.instance.driverId ?? '';

  @override
  void initState() {
    super.initState();

    // Connect socket — modal is handled globally in main.dart
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DriverSocketService.instance.connectDashboard(_driverId);
    });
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
    final items = [
      ('Carte', Icons.map_outlined, const MainShell()),
      ('Historique', Icons.history, const HistoryScreen()),
      ('Portefeuille', Icons.account_balance_wallet_outlined, const WalletScreen()),
      ('Profil', Icons.person_outline, const ProfileScreen())
    ];
    return Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
      const PageTitle('GO212 Driver'),
      for (final item in items)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Panel(
                ListTile(
                    leading: Icon(item.$2, color: AppColors.primary),
                    title: Text(item.$1),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _navigate(context, item.$3)),
                inset: 4))
    ]));
  }
}

class _BookingOfferSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _BookingOfferSheet({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_BookingOfferSheet> createState() => _BookingOfferSheetState();
}

class _BookingOfferSheetState extends State<_BookingOfferSheet> with TickerProviderStateMixin {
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
