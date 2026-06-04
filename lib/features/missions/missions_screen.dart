import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/widgets/mission_card.dart';
import 'package:driver_app/features/missions/mission_details_screen.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';

class MissionsScreen extends StatefulWidget {
  const MissionsScreen({super.key});
  @override
  State<MissionsScreen> createState() => _MissionsScreenState();
}

class _MissionsScreenState extends State<MissionsScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() { super.initState(); _tab = TabController(length: 3, vsync: this); }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final store = DriverStore.instance;
    final pending = store.missions.where((m) => m.status == MissionStatus.pending).toList();
    final active = store.missions.where((m) => m.status == MissionStatus.active).toList();
    final all = store.missions.where((m) => m.status != MissionStatus.completed).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Premium Header ──
          Container(
            decoration: const BoxDecoration(
              gradient: AppColors.gradientPrimary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Mes Missions', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                  Text('Casablanca · Zone active', style: GoogleFonts.inter(fontSize: 13, color: Colors.white.withOpacity(0.75))),
                  const SizedBox(height: 16),
                  // Tab bar with custom style
                  Container(
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
                    child: TabBar(
                      controller: _tab,
                      indicator: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelStyle: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700),
                      unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w500),
                      labelColor: AppColors.primary,
                      unselectedLabelColor: Colors.white.withOpacity(0.8),
                      padding: const EdgeInsets.all(4),
                      tabs: [
                        Tab(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('Reçues'), if (pending.isNotEmpty) ...[const SizedBox(width: 6), _Badge(pending.length)]])),
                        Tab(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('En cours'), if (active.isNotEmpty) ...[const SizedBox(width: 6), _Badge(active.length, active: true)]])),
                        const Tab(text: 'Toutes'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                ]),
              ),
            ),
          ),

          // ── Content ──
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                _MissionList(missions: pending, onRefresh: () => setState(() {})),
                _MissionList(missions: active, onRefresh: () => setState(() {})),
                _MissionList(missions: all, onRefresh: () => setState(() {})),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MissionList extends StatelessWidget {
  final List<Mission> missions;
  final VoidCallback onRefresh;
  const _MissionList({required this.missions, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    if (missions.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 72, height: 72,
          decoration: BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle),
          child: const Icon(Icons.inbox_rounded, color: Colors.white, size: 34)),
        const SizedBox(height: 16),
        Text('Aucune mission', style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
        const SizedBox(height: 6),
        Text('Restez en ligne pour recevoir\nde nouvelles demandes.', textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
      ]));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      itemCount: missions.length,
      itemBuilder: (ctx, i) {
        final m = missions[i];
        return MissionCard(
          mission: m,
          onTap: () async {
            await Navigator.push(ctx, MaterialPageRoute(builder: (_) =>
                m.status == MissionStatus.active
                    ? MissionTrackingScreen(mission: m)
                    : MissionDetailsScreen(mission: m)));
            onRefresh();
          },
        );
      },
    );
  }
}

class _Badge extends StatelessWidget {
  final int count; final bool active;
  const _Badge(this.count, {this.active = false});
  @override
  Widget build(BuildContext context) => Container(
    width: 18, height: 18,
    decoration: BoxDecoration(
      color: active ? AppColors.info : AppColors.danger,
      shape: BoxShape.circle,
    ),
    child: Center(child: Text('$count', style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white))),
  );
}
