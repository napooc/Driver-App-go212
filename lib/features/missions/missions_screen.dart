import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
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
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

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
          const PageTitle('Mes missions'),
          TabBar(controller: _tab, isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: 'Reçues (${pending.length})'),
            Tab(text: 'En cours (${active.length})'),
            const Tab(text: 'Toutes')
          ]),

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
      return const Center(child: Notice('Aucune mission pour le moment'));
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      itemCount: missions.length,
      itemBuilder: (ctx, i) {
        final m = missions[i];
        return MissionCard(
          mission: m,
          onTap: () async {
            await Navigator.push(
                ctx,
                MaterialPageRoute(
                    builder: (_) => m.status == MissionStatus.active
                        ? MissionTrackingScreen(mission: m)
                        : MissionDetailsScreen(mission: m)));
            onRefresh();
          },
        );
      },
    );
  }
}
