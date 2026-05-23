import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/data/mock_data.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/core/widgets/mission_card.dart';
import 'package:driver_app/features/missions/mission_details_screen.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:latlong2/latlong.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  bool _isOnline = true;
  final _sheetCtrl = DraggableScrollableController();
  final LatLng _driverPos = const LatLng(33.5731, -7.5898);
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
  }

  @override
  void dispose() { _pulseCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final active = MockData.missions.where((m) => m.status == MissionStatus.active).toList();
    final pending = MockData.missions.where((m) => m.status == MissionStatus.pending).toList();
    final completed = MockData.missions.where((m) => m.status == MissionStatus.completed).toList();
    final todayEarnings = completed.fold<double>(0, (s, m) => s + m.price) + active.fold<double>(0, (s, m) => s + m.price);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            // ── Full screen Map ──
            Positioned.fill(
              child: MapWidget(
                driverPosition: _driverPos,
                destination: _isOnline && pending.isNotEmpty ? CasablancaRoutes.ainDiab : null,
                routePoints: _isOnline && pending.isNotEmpty ? [_driverPos, const LatLng(33.578, -7.610), CasablancaRoutes.ainDiab] : null,
                zoom: 14.0,
                showControls: true,
              ),
            ),

            // ── Top floating header ──
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 16, right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 6))],
                ),
                child: Row(children: [
                  // Logo
                  Container(
                    width: 46, height: 46,
                    decoration: BoxDecoration(
                      gradient: AppColors.gradientPrimary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: ClipRRect(borderRadius: BorderRadius.circular(11), child: Image.asset(AppAssets.logo, fit: BoxFit.cover)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Bonjour, ${MockData.driverName} 👋', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.text)),
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 7, height: 7, decoration: BoxDecoration(
                          color: _isOnline ? AppColors.success : AppColors.textHint,
                          shape: BoxShape.circle,
                          boxShadow: _isOnline ? [BoxShadow(color: AppColors.success.withOpacity(0.5 * _pulseCtrl.value + 0.2), blurRadius: 6)] : null,
                        )),
                        const SizedBox(width: 6),
                        Text(_isOnline ? 'EN LIGNE · ACTIF' : 'HORS LIGNE',
                          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5,
                            color: _isOnline ? AppColors.success : AppColors.textHint)),
                      ]),
                    ),
                  ])),
                  // Notification button
                  if (pending.isNotEmpty)
                    Stack(clipBehavior: Clip.none, children: [
                      Container(width: 42, height: 42, decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(13)),
                        child: const Icon(Icons.notifications_rounded, size: 20, color: AppColors.textSecondary)),
                      Positioned(top: -2, right: -2, child: Container(width: 14, height: 14,
                        decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                        child: Center(child: Text('${pending.length}', style: GoogleFonts.inter(fontSize: 8, fontWeight: FontWeight.w900, color: Colors.white))))),
                    ]),
                  const SizedBox(width: 8),
                  // Online toggle
                  GestureDetector(
                    onTap: () => setState(() { _isOnline = !_isOnline; MockData.isOnline = _isOnline; }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 52, height: 30,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: _isOnline ? AppColors.success : AppColors.divider,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: _isOnline ? [BoxShadow(color: AppColors.success.withOpacity(0.3), blurRadius: 8)] : null,
                      ),
                      child: AnimatedAlign(
                        duration: const Duration(milliseconds: 250),
                        alignment: _isOnline ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),

            // ── Floating Stats Row ──
            if (_isOnline) Positioned(
              top: MediaQuery.of(context).padding.top + 82,
              left: 16, right: 16,
              child: Row(children: [
                Expanded(child: _FloatStat(
                  label: 'Gains du jour',
                  value: '${todayEarnings.toStringAsFixed(0)} MAD',
                  icon: Icons.trending_up_rounded,
                  color: AppColors.success,
                )),
                const SizedBox(width: 8),
                Expanded(child: _FloatStat(
                  label: 'Missions',
                  value: '${pending.length + active.length}',
                  icon: Icons.assignment_rounded,
                  color: AppColors.info,
                )),
                const SizedBox(width: 8),
                Expanded(child: _FloatStat(
                  label: 'Terminées',
                  value: '${completed.length}',
                  icon: Icons.check_circle_rounded,
                  color: AppColors.primary,
                )),
              ]),
            ),

            // ── Bottom DraggableSheet ──
            if (_isOnline)
              DraggableScrollableSheet(
                controller: _sheetCtrl,
                initialChildSize: 0.34,
                minChildSize: 0.14,
                maxChildSize: 0.9,
                snap: true,
                snapSizes: const [0.34, 0.6, 0.9],
                builder: (context, scrollCtrl) => Container(
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceWarm,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                    boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 30, offset: Offset(0, -8))],
                  ),
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                    children: [
                      Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),

                      // Header
                      Row(children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Missions à proximité', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
                          Text('Casablanca · Zone active', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                        ]),
                        const Spacer(),
                        if (pending.isNotEmpty) Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(gradient: AppColors.gradientPrimary, borderRadius: BorderRadius.circular(20)),
                          child: Text('${pending.length} NOUVELLE${pending.length > 1 ? 'S' : ''}',
                            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
                        ),
                      ]),
                      const SizedBox(height: 16),

                      // Active missions
                      if (active.isNotEmpty) ...[
                        _SectionLabel('EN COURS', AppColors.primary),
                        const SizedBox(height: 10),
                        ...active.map((m) => _ActiveMiniCard(
                          mission: m,
                          onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: m))); setState(() {}); },
                        )),
                        const SizedBox(height: 16),
                      ],

                      // Pending missions
                      _SectionLabel('DEMANDES DISPONIBLES', AppColors.textSecondary),
                      const SizedBox(height: 12),

                      if (pending.isEmpty)
                        _EmptyRadar()
                      else
                        ...pending.map((m) => MissionCard(
                          mission: m,
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => MissionDetailsScreen(mission: m)));
                            setState(() {});
                          },
                        )),
                    ],
                  ),
                ),
              )
            else
              _OfflineBanner(onGoOnline: () => setState(() { _isOnline = true; MockData.isOnline = true; })),
          ],
        ),
      ),
    );
  }
}

// ── Floating stat card ──
class _FloatStat extends StatelessWidget {
  final String label, value; final IconData icon; final Color color;
  const _FloatStat({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surface, borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))],
    ),
    child: Row(children: [
      Container(width: 28, height: 28, decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(9)),
        child: Icon(icon, size: 14, color: color)),
      const SizedBox(width: 7),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: GoogleFonts.inter(fontSize: 8, fontWeight: FontWeight.w600, color: AppColors.textHint, letterSpacing: 0.3)),
        Text(value, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.text)),
      ])),
    ]),
  );
}

// ── Section label ──
class _SectionLabel extends StatelessWidget {
  final String text; final Color color;
  const _SectionLabel(this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(width: 3, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8),
    Text(text, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: color, letterSpacing: 1)),
  ]);
}

// ── Active mission mini card ──
class _ActiveMiniCard extends StatelessWidget {
  final Mission mission; final VoidCallback onTap;
  const _ActiveMiniCard({required this.mission, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [mission.service.color.withOpacity(0.08), AppColors.surface], begin: Alignment.centerLeft, end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mission.service.color.withOpacity(0.3), width: 1.5),
      ),
      child: Row(children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(gradient: LinearGradient(colors: [mission.service.color, mission.service.color.withOpacity(0.7)]), borderRadius: BorderRadius.circular(12)),
          child: Icon(mission.service.icon, color: Colors.white, size: 18)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('En cours → ${mission.clientName}', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.text)),
          Text(mission.currentStep.label, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: mission.service.color)),
        ])),
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Continuer', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
            const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.primary),
          ])),
      ]),
    ),
  );
}

// ── Empty state ──
class _EmptyRadar extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle, boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.2), blurRadius: 20)]),
        child: const Icon(Icons.radar_rounded, color: Colors.white, size: 32)),
      const SizedBox(height: 16),
      Text('En attente de courses...', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
      const SizedBox(height: 6),
      Text('Restez connecté.\nLes nouvelles missions apparaîtront ici.', textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
    ]),
  );
}

// ── Offline banner ──
class _OfflineBanner extends StatelessWidget {
  final VoidCallback onGoOnline;
  const _OfflineBanner({required this.onGoOnline});
  @override
  Widget build(BuildContext context) => Positioned(
    bottom: 24, left: 20, right: 20,
    child: Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(children: [
        Container(width: 52, height: 52, decoration: BoxDecoration(color: AppColors.danger.withOpacity(0.1), shape: BoxShape.circle),
          child: const Icon(Icons.wifi_off_rounded, color: AppColors.danger, size: 26)),
        const SizedBox(height: 12),
        Text('Vous êtes hors ligne', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
        const SizedBox(height: 6),
        Text('Activez votre statut pour recevoir des courses à Casablanca.',
          textAlign: TextAlign.center, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, height: 52, child: ElevatedButton(
          onPressed: onGoOnline,
          child: Text('Aller en ligne', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
        )),
      ]),
    ),
  );
}
