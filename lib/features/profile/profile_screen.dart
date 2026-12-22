import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/profile/help_support_screen.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';

class ProfileScreen extends StatelessWidget {
  final bool? available;
  const ProfileScreen({super.key, this.available});

  @override
  Widget build(BuildContext context) {
    final store = DriverStore.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: PageTitle('Profil')),
          SliverToBoxAdapter(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Panel(Column(children: [
                    Row(children: [
                      const CircleAvatar(
                          radius: 25,
                          backgroundColor: AppColors.softGreen,
                          child: Icon(Icons.person_outline, color: AppColors.primary, size: 28)),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(store.driverName ?? 'Chauffeur',
                            style: Theme.of(context).textTheme.headlineMedium),
                        Text(store.driverPhone ?? ''),
                        if (available != null)
                          Pill(available! ? 'En ligne' : 'Hors ligne',
                              tint: available! ? AppColors.primaryDark : AppColors.textSecondary)
                      ]))
                    ]),
                    const Divider(height: 30),
                    Row(children: [
                      Metric('Note', '${store.driverRating}'),
                      Metric('Terminées', '${store.totalCompleted}'),
                      Metric('Gains', dh(store.totalEarnings))
                    ])
                  ])))),
          // ── Menu Items ──
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _sectionTitle('COMPTE'),
                const SizedBox(height: 12),
                _InfoCard(store),
                const SizedBox(height: 20),

                _sectionTitle('SUPPORT'),
                const SizedBox(height: 12),
                _MenuItem(
                  Icons.help_outline_rounded,
                  'Aide & Support',
                  'FAQ, contact GO212',
                  AppColors.info,
                  () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const HelpSupportScreen())),
                ),
                const SizedBox(height: 20),

                // Danger zone
                _MenuItem(
                  Icons.logout_rounded,
                  'Se déconnecter',
                  'Revenir à l\'écran de connexion',
                  AppColors.danger,
                  () => _logout(context),
                  isRed: true,
                ),
                const SizedBox(height: 24),

                Center(
                  child: Text(
                    'GO212 Driver',
                    style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Text(t,
            style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.textHint,
                letterSpacing: 1.2)),
      );

  void _logout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Déconnexion',
            style: GoogleFonts.outfit(fontWeight: FontWeight.w800, color: AppColors.text)),
        content: Text('Êtes-vous sûr de vouloir vous déconnecter de GO212 Driver ?',
            style: GoogleFonts.inter(fontSize: 14, color: AppColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Annuler', style: GoogleFonts.inter(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Clear stored credentials securely
              const storage = AppStorage.instance;
              await storage.delete(key: 'access_token');
              await storage.delete(key: 'refresh_token');
              // Disconnect socket
              DriverSocketService.instance.disconnect();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (r) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text('Déconnecter',
                style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

// ── Read-only info card ──────────────────────────────────────────
class _InfoCard extends StatelessWidget {
  final DriverStore store;
  const _InfoCard(this.store);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: AppColors.text.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(children: [
        _InfoRow(Icons.person_outline_rounded, 'Nom', store.driverName ?? '—', AppColors.info),
        const Divider(height: 20, thickness: 0.5),
        _InfoRow(Icons.phone_outlined, 'Téléphone', store.driverPhone ?? '—', AppColors.primary),
        if (store.driverEmail != null && store.driverEmail!.isNotEmpty) ...[
          const Divider(height: 20, thickness: 0.5),
          _InfoRow(Icons.email_outlined, 'Email', store.driverEmail!, AppColors.warning),
        ],
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _InfoRow(this.icon, this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: GoogleFonts.inter(
                  fontSize: 11, color: AppColors.textHint, fontWeight: FontWeight.w500)),
          Text(value,
              style: GoogleFonts.outfit(
                  fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w600)),
        ])),
      ]);
}

// ── Shared widgets ───────────────────────────────────────────────
class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label, subtitle;
  final Color color;
  final VoidCallback onTap;
  final bool isRed;
  const _MenuItem(this.icon, this.label, this.subtitle, this.color, this.onTap,
      {this.isRed = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                      color: AppColors.text.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4))
                ],
              ),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, size: 21, color: color),
                ),
                const SizedBox(width: 14),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label,
                      style: GoogleFonts.outfit(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isRed ? AppColors.danger : AppColors.text)),
                  Text(subtitle, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint)),
                ])),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 13, color: isRed ? AppColors.danger : AppColors.textHint),
              ]),
            ),
          ),
        ),
      );
}
