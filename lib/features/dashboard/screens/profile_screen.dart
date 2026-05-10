import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/core/data/mock_data.dart';
import 'package:driver_app/features/auth/screens/login_screen.dart';
import 'package:driver_app/features/profile/screens/personal_info_screen.dart';
import 'package:driver_app/features/profile/screens/vehicle_screen.dart';
import 'package:driver_app/features/profile/screens/documents_screen.dart';
import 'package:driver_app/features/profile/screens/settings_screen.dart';
import 'package:driver_app/features/profile/screens/help_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: Column(
        children: [
          // ── Green header ──
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFF00C16A), Color(0xFF009B52), Color(0xFF007A40)],
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                child: Column(
                  children: [
                    const Text('Mon Profil', style: TextStyle(fontFamily: 'Inter', fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 24),
                    Container(
                      width: 80, height: 80,
                      decoration: BoxDecoration(
                        color: Colors.white, borderRadius: BorderRadius.circular(24),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 16, offset: const Offset(0, 6))],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(MockData.driverName, style: const TextStyle(fontFamily: 'Inter', fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(MockData.driverPhone, style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: Colors.white.withOpacity(0.8))),
                    const SizedBox(height: 18),
                    Row(children: [
                      _PS(Icons.star_rounded, '${MockData.driverRating}', 'Note'),
                      const SizedBox(width: 10),
                      _PS(Icons.two_wheeler_rounded, '${MockData.totalTrips}', 'Courses'),
                      const SizedBox(width: 10),
                      _PS(Icons.account_balance_wallet_rounded, '${MockData.driverBalance.toStringAsFixed(0)}', 'DH'),
                    ]),
                  ],
                ),
              ),
            ),
          ),

          // ── Menu ──
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              children: [
                _MI(icon: Icons.person_outline_rounded, label: 'Informations personnelles',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PersonalInfoScreen()))),
                _MI(icon: Icons.two_wheeler_rounded, label: 'Mon véhicule',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VehicleScreen()))),
                _MI(icon: Icons.description_outlined, label: 'Documents',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DocumentsScreen()))),
                _MI(icon: Icons.settings_outlined, label: 'Paramètres',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
                _MI(icon: Icons.help_outline_rounded, label: 'Aide & Support',
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen()))),
                const SizedBox(height: 8),
                _MI(icon: Icons.logout_rounded, label: 'Se déconnecter', isRed: true,
                  onTap: () => _showLogoutDialog(context)),
                const SizedBox(height: 16),
                const Center(child: Text('GO212 Driver v1.0.0', style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.textHint))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Déconnexion', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700)),
        content: const Text('Êtes-vous sûr de vouloir vous déconnecter ?', style: TextStyle(fontFamily: 'Inter')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler', style: TextStyle(fontFamily: 'Inter', color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginScreen()), (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.statusRefused,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Déconnecter', style: TextStyle(fontFamily: 'Inter', color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _PS extends StatelessWidget {
  final IconData icon; final String value, label;
  const _PS(this.icon, this.value, this.label);
  @override
  Widget build(BuildContext context) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Icon(icon, color: Colors.white, size: 20), const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: Colors.white.withOpacity(0.7))),
      ]),
    ));
  }
}

class _MI extends StatelessWidget {
  final IconData icon; final String label; final VoidCallback onTap; final bool isRed;
  const _MI({required this.icon, required this.label, required this.onTap, this.isRed = false});
  @override
  Widget build(BuildContext context) {
    final c = isRed ? AppTheme.statusRefused : AppTheme.primaryGreen;
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Material(
      color: Colors.white, borderRadius: BorderRadius.circular(14),
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(14), child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: AppTheme.cardShadow),
        child: Row(children: [
          Container(width: 38, height: 38, decoration: BoxDecoration(color: c.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 20, color: c)),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w500,
            color: isRed ? AppTheme.statusRefused : AppTheme.textPrimary))),
          Icon(Icons.arrow_forward_ios_rounded, size: 14, color: isRed ? AppTheme.statusRefused : AppTheme.textHint),
        ]),
      )),
    ));
  }
}
