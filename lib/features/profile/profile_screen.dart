import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/driver_availability.dart';
import 'package:driver_app/core/repositories/auth_repository.dart';
import 'package:driver_app/core/state/driver_availability_controller.dart';
import 'package:driver_app/features/auth/login_screen.dart';
import 'package:driver_app/features/profile/help_support_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = DriverStore.instance;
    final availability = DriverAvailabilityController.instance;
    return AnimatedBuilder(
      animation: Listenable.merge([store, availability]),
      builder: (context, _) {
        final avail = availability.state;
        final isOnline = avail.displayStatus == DriverDisplayStatus.online ||
            avail.displayStatus == DriverDisplayStatus.onMission;
        return Scaffold(
          backgroundColor: AppColors.background,
          body: CustomScrollView(
            slivers: [
              // ── Premium Profile Header ──
              SliverToBoxAdapter(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: AppColors.gradientPrimary,
                    borderRadius:
                        BorderRadius.vertical(bottom: Radius.circular(32)),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                      child: Column(children: [
                        Row(children: [
                          Text(
                            'Mon Profil',
                            style: GoogleFonts.outfit(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: Colors.white),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25)),
                            ),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: isOnline
                                      ? const Color(0xFF00FF7F)
                                      : Colors.white54,
                                  shape: BoxShape.circle,
                                  boxShadow: isOnline
                                      ? [
                                          BoxShadow(
                                              color: const Color(0xFF00FF7F)
                                                  .withValues(alpha: 0.6),
                                              blurRadius: 6)
                                        ]
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                avail.displayLabel.toUpperCase(),
                                style: GoogleFonts.inter(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.8),
                              ),
                            ]),
                          ),
                        ]),
                    const SizedBox(height: 28),

                    // Avatar
                    Container(
                      width: 88, height: 88,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: AppColors.gold.withValues(alpha: 0.6), width: 2.5),
                        boxShadow: [BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 20, offset: const Offset(0, 8))],
                      ),
                      padding: const EdgeInsets.all(5),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(AppAssets.logo, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Name
                    Text(
                      store.driverName ?? 'Driver GO212',
                      style: GoogleFonts.outfit(
                        fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    const SizedBox(height: 3),
                    // Phone
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.phone_rounded, size: 13, color: Colors.white60),
                      const SizedBox(width: 5),
                      Text(
                        store.driverPhone ?? '',
                        style: GoogleFonts.inter(fontSize: 13, color: Colors.white.withValues(alpha: 0.75)),
                      ),
                    ]),
                    const SizedBox(height: 20),

                    // Stats row
                    Row(children: [
                      _PStat('${store.driverRating}', 'Note', Icons.star_rounded),
                      _Divider(),
                      _PStat('${store.totalCompleted}', 'Courses', Icons.motorcycle_rounded),
                      _Divider(),
                      _PStat(store.totalEarnings.toStringAsFixed(0), 'DH', Icons.payments_rounded),
                      _Divider(),
                      const _PStat('GO212', 'Driver', Icons.workspace_premium_rounded),
                    ]),
                  ]),
                ),
              ),
            ),
          ),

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
                    context,
                    MaterialPageRoute(builder: (_) => const HelpSupportScreen())),
                ),
                const SizedBox(height: 20),

                // Explicit shift end (independent from connectivity)
                if (avail.shiftState == DriverShiftState.onShift &&
                    !avail.hasActiveMission) ...[
                  _MenuItem(
                    Icons.stop_circle_outlined,
                    'Terminer mon service',
                    'Arrêter le suivi de position',
                    Colors.orange.shade800,
                    () => availability.endShift(),
                  ),
                  const SizedBox(height: 8),
                ],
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
                    'GO212 Driver · v1.0.0 · Casablanca 🇲🇦',
                    style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
      },
    );
  }

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(t,
      style: GoogleFonts.inter(
        fontSize: 11, fontWeight: FontWeight.w800,
        color: AppColors.textHint, letterSpacing: 1.2)),
  );

  void _logout(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Déconnexion',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800, color: AppColors.text)),
        content: Text(
          'Êtes-vous sûr de vouloir vous déconnecter de GO212 Driver ?',
          style: GoogleFonts.inter(fontSize: 14, color: AppColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Annuler',
              style: GoogleFonts.inter(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await AuthRepository.instance.logout();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (r) => false,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12))),
            child: Text('Déconnecter',
              style: GoogleFonts.inter(
                color: Colors.white, fontWeight: FontWeight.w600)),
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
        boxShadow: [BoxShadow(
          color: AppColors.text.withValues(alpha: 0.04),
          blurRadius: 12, offset: const Offset(0, 4))],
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
      width: 36, height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, size: 18, color: color),
    ),
    const SizedBox(width: 12),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
          style: GoogleFonts.inter(
            fontSize: 11, color: AppColors.textHint, fontWeight: FontWeight.w500)),
        Text(value,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w600)),
      ]),
    ),
  ]);
}

// ── Shared widgets ───────────────────────────────────────────────
class _PStat extends StatelessWidget {
  final String v, l; final IconData icon;
  const _PStat(this.v, this.l, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(child: Column(children: [
    Icon(icon, color: Colors.white, size: 18),
    const SizedBox(height: 4),
    Text(v, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
    Text(l, style: GoogleFonts.inter(fontSize: 10, color: Colors.white.withValues(alpha: 0.7))),
  ]));
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
    Container(width: 1, height: 36, color: Colors.white.withValues(alpha: 0.2));
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label, subtitle;
  final Color color;
  final VoidCallback onTap;
  final bool isRed;
  const _MenuItem(this.icon, this.label, this.subtitle, this.color, this.onTap, {this.isRed = false});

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
            boxShadow: [BoxShadow(
              color: AppColors.text.withValues(alpha: 0.04),
              blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, size: 21, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                style: GoogleFonts.outfit(
                  fontSize: 15, fontWeight: FontWeight.w600,
                  color: isRed ? AppColors.danger : AppColors.text)),
              Text(subtitle,
                style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint)),
            ])),
            Icon(Icons.arrow_forward_ios_rounded,
              size: 13,
              color: isRed ? AppColors.danger : AppColors.textHint),
          ]),
        ),
      ),
    ),
  );
}
