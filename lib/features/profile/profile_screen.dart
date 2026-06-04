import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/profile/documents_screen.dart';
import 'package:driver_app/features/profile/settings_screen.dart';
import 'package:driver_app/features/profile/help_support_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // ── Premium Profile Header ──
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: AppColors.gradientPrimary,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  child: Column(children: [
                    Row(children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 38, height: 38,
                          decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('Profil Driver', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withOpacity(0.25))),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 7, height: 7, decoration: BoxDecoration(color: const Color(0xFF00FF7F), shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: const Color(0xFF00FF7F).withOpacity(0.6), blurRadius: 6)])),
                          const SizedBox(width: 6),
                          Text('ACTIF', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 24),
                    // Avatar
                    Stack(children: [
                      Container(
                        width: 90, height: 90,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: AppColors.gold.withOpacity(0.5), width: 2.5),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 16, offset: const Offset(0, 8))],
                        ),
                        padding: const EdgeInsets.all(4),
                        child: ClipRRect(borderRadius: BorderRadius.circular(22), child: Image.asset(AppAssets.logo, fit: BoxFit.cover)),
                      ),
                      Positioned(bottom: 0, right: 0, child: Container(
                        width: 26, height: 26,
                        decoration: BoxDecoration(gradient: AppColors.gradientGold, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                        child: const Icon(Icons.edit_rounded, size: 12, color: AppColors.primaryDeep),
                      )),
                    ]),
                    const SizedBox(height: 14),
                    Text(DriverStore.instance.driverName ?? '', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(DriverStore.instance.driverPhone ?? '', style: GoogleFonts.inter(fontSize: 13, color: Colors.white.withOpacity(0.75))),
                    const SizedBox(height: 20),
                    // Stats row
                    Row(children: [
                      _PStat('${DriverStore.instance.driverRating}', 'Note', Icons.star_rounded),
                      _Divider(),
                      _PStat('${DriverStore.instance.totalCompleted}', 'Courses', Icons.motorcycle_rounded),
                      _Divider(),
                      _PStat('${DriverStore.instance.totalEarnings.toStringAsFixed(0)}', 'MAD', Icons.payments_rounded),
                      _Divider(),
                      _PStat('Dev', 'Mode', Icons.workspace_premium_rounded),
                    ]),
                  ]),
                ),
              ),
            ),
          ),

          // ── Menu Items ──
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
            sliver: SliverList(delegate: SliverChildListDelegate([
              _SectionTitle('COMPTE'),
              const SizedBox(height: 12),
              _MenuItem(Icons.person_outline_rounded, 'Informations personnelles', 'Nom, téléphone, email', AppColors.info, () => _editInfo(context)),
              _MenuItem(Icons.two_wheeler_rounded, 'Mon véhicule', 'Honda PCX 125 · 2023', AppColors.primary, () => _editVehicle(context)),
              const SizedBox(height: 20),
              _SectionTitle('DOCUMENTS'),
              const SizedBox(height: 12),
              _MenuItem(Icons.folder_open_rounded, 'Mes documents', 'CIN, Permis, Assurance...', AppColors.warning, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DocumentsScreen()))),
              const SizedBox(height: 20),
              _SectionTitle('APPLICATION'),
              const SizedBox(height: 12),
              _MenuItem(Icons.settings_outlined, 'Paramètres', 'Notifications, langue, thème', AppColors.textSecondary, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
              _MenuItem(Icons.help_outline_rounded, 'Aide & Support', 'FAQ, contact GO212', AppColors.info, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpSupportScreen()))),
              const SizedBox(height: 20),
              _MenuItem(Icons.logout_rounded, 'Se déconnecter', 'Revenir à l\'écran de connexion', AppColors.danger, () => _logout(context), isRed: true),
              const SizedBox(height: 16),
              Center(child: Text('GO212 Driver · v1.0.0 · Casablanca 🇲🇦', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint))),
            ])),
          ),
        ],
      ),
    );
  }

  Widget _SectionTitle(String t) => Padding(padding: const EdgeInsets.only(left: 4),
    child: Text(t, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textHint, letterSpacing: 1.2)));

  void _editInfo(BuildContext context) {
    final nameCtrl = TextEditingController(text: DriverStore.instance.driverName ?? '');
    final phoneCtrl = TextEditingController(text: DriverStore.instance.driverPhone ?? '');
    final emailCtrl = TextEditingController(text: DriverStore.instance.driverEmail ?? '');
    _showSheet(context, 'Informations personnelles', [
      _field('Nom complet', nameCtrl, Icons.person_outline_rounded),
      _field('Téléphone', phoneCtrl, Icons.phone_outlined),
      _field('Email', emailCtrl, Icons.email_outlined),
    ], () { /* read-only dev account */ });
  }

  void _editVehicle(BuildContext context) {
    _showSheet(context, 'Mon véhicule', [
      _field('Marque', TextEditingController(text: 'Honda'), Icons.directions_car_rounded),
      _field('Modèle', TextEditingController(text: 'PCX 125'), Icons.category_rounded),
      _field('Immatriculation', TextEditingController(text: '12345-A-67'), Icons.badge_outlined),
    ], () {});
  }

  void _showSheet(BuildContext context, String title, List<Widget> fields, VoidCallback onSave) {
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        decoration: const BoxDecoration(color: AppColors.surfaceWarm, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text(title, style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text)),
          const SizedBox(height: 24),
          ...fields,
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, height: 54, child: ElevatedButton(
            onPressed: () { onSave(); Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('✅ Modifié avec succès'), backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))); },
            child: Text('Sauvegarder', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          )),
        ])),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, IconData icon) => Padding(padding: const EdgeInsets.only(bottom: 14),
    child: TextField(controller: ctrl, style: GoogleFonts.inter(fontSize: 14, color: AppColors.text), decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon, color: AppColors.primary, size: 20))));

  void _logout(BuildContext context) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text('Déconnexion', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
      content: Text('Êtes-vous sûr de vouloir vous déconnecter de GO212 Driver ?', style: GoogleFonts.inter(fontSize: 14)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Annuler', style: GoogleFonts.inter(color: AppColors.textSecondary))),
        ElevatedButton(onPressed: () { Navigator.pop(ctx); Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false); },
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: Text('Déconnecter', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600))),
      ],
    ));
  }
}

class _PStat extends StatelessWidget {
  final String v, l; final IconData icon;
  const _PStat(this.v, this.l, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(child: Column(children: [
    Icon(icon, color: Colors.white, size: 18),
    const SizedBox(height: 4),
    Text(v, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
    Text(l, style: GoogleFonts.inter(fontSize: 10, color: Colors.white.withOpacity(0.7))),
  ]));
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 36, color: Colors.white.withOpacity(0.2));
}

class _MenuItem extends StatelessWidget {
  final IconData icon; final String label, subtitle; final Color color; final VoidCallback onTap; final bool isRed;
  const _MenuItem(this.icon, this.label, this.subtitle, this.color, this.onTap, {this.isRed = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 4))]),
          child: Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, size: 21, color: color)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w600, color: isRed ? AppColors.danger : AppColors.text)),
              Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint)),
            ])),
            Icon(Icons.arrow_forward_ios_rounded, size: 13, color: isRed ? AppColors.danger : AppColors.textHint),
          ]),
        ),
      ),
    ),
  );
}
