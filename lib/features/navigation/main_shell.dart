import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/features/dashboard/dashboard_screen.dart';
import 'package:driver_app/features/missions/missions_screen.dart';
import 'package:driver_app/features/history/history_screen.dart';
import 'package:driver_app/features/wallet/wallet_screen.dart';
import 'package:driver_app/features/profile/profile_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with SingleTickerProviderStateMixin {
  int _idx = 0;
  late AnimationController _lineCtrl;

  final _screens = const [DashboardScreen(), MissionsScreen(), HistoryScreen(), WalletScreen(), ProfileScreen()];

  final _navItems = const [
    _NavDef(Icons.map_rounded, Icons.map_rounded, 'Carte'),
    _NavDef(Icons.assignment_rounded, Icons.assignment_outlined, 'Missions'),
    _NavDef(Icons.history_rounded, Icons.history_rounded, 'Historique'),
    _NavDef(Icons.account_balance_wallet_rounded, Icons.account_balance_wallet_outlined, 'Wallet'),
    _NavDef(Icons.person_rounded, Icons.person_outline_rounded, 'Profil'),
  ];

  @override
  void initState() {
    super.initState();
    _lineCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    _lineCtrl.forward();
  }

  @override
  void dispose() { _lineCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _idx, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(color: AppColors.text.withOpacity(0.07), blurRadius: 24, offset: const Offset(0, -4)),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // ── Back to Menu button ──
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Icon(Icons.grid_view_rounded, size: 22, color: AppColors.textHint),
                  ),
                ),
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
                      padding: EdgeInsets.symmetric(horizontal: isActive ? 16 : 10, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: isActive ? AppColors.gradientPrimary : null,
                        color: isActive ? null : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: isActive ? [BoxShadow(color: AppColors.primary.withOpacity(0.25), blurRadius: 12, offset: const Offset(0, 4))] : null,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(isActive ? def.activeIcon : def.icon, size: 22, color: isActive ? Colors.white : AppColors.textHint),
                        if (isActive) ...[
                          const SizedBox(width: 7),
                          Text(def.label, style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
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

class _NavDef {
  final IconData activeIcon, icon;
  final String label;
  const _NavDef(this.activeIcon, this.icon, this.label);
}
