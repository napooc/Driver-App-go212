import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/core/data/mock_data.dart';
import 'package:driver_app/features/missions/models/mission_model.dart';
import 'package:driver_app/features/missions/screens/mission_detail_screen.dart';
import 'package:intl/intl.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final completedMissions = MockData.missions
        .where((m) => m.status == MissionStatus.completed)
        .toList()
      ..sort((a, b) => b.scheduledTime.compareTo(a.scheduledTime));

    final totalEarned = completedMissions.fold<double>(0, (sum, m) => sum + m.price);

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
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40, height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white, borderRadius: BorderRadius.circular(12),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8)],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text('Historique',
                            style: TextStyle(fontFamily: 'Inter', fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        _HStat(Icons.check_circle_rounded, '${completedMissions.length}', 'Terminées'),
                        const SizedBox(width: 10),
                        _HStat(Icons.attach_money_rounded, '${totalEarned.toStringAsFixed(0)} DH', 'Total gagné'),
                        const SizedBox(width: 10),
                        _HStat(Icons.star_rounded, '${MockData.driverRating}', 'Note'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── History list ──
          Expanded(
            child: completedMissions.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 80, height: 80,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryGreen.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Icon(Icons.history_rounded, size: 40, color: AppTheme.primaryGreen),
                        ),
                        const SizedBox(height: 16),
                        const Text('Aucune mission terminée',
                            style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w500, color: AppTheme.textHint)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                    itemCount: completedMissions.length,
                    itemBuilder: (context, index) {
                      final mission = completedMissions[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _HistoryCard(
                          mission: mission,
                          onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => MissionDetailScreen(mission: mission))),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _HStat extends StatelessWidget {
  final IconData icon; final String value, label;
  const _HStat(this.icon, this.value, this.label);
  @override
  Widget build(BuildContext context) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Icon(icon, color: Colors.white, size: 20), const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: Colors.white.withOpacity(0.7))),
      ]),
    ));
  }
}

class _HistoryCard extends StatelessWidget {
  final Mission mission; final VoidCallback onTap;
  const _HistoryCard({required this.mission, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: AppTheme.cardShadow),
        child: Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: mission.type.color.withOpacity(0.1), borderRadius: BorderRadius.circular(14)),
            child: Icon(mission.type.icon, color: mission.type.color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(mission.clientName, style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: mission.type.color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                child: Text(mission.type.label, style: TextStyle(fontFamily: 'Inter', fontSize: 10, fontWeight: FontWeight.w600, color: mission.type.color)),
              ),
              const SizedBox(width: 8),
              Text(DateFormat('dd/MM · HH:mm').format(mission.scheduledTime),
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.textSecondary)),
            ]),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${mission.price.toStringAsFixed(0)} DH',
                style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen)),
            const SizedBox(height: 4),
            const Icon(Icons.check_circle_rounded, size: 16, color: AppTheme.statusCompleted),
          ]),
        ]),
      ),
    );
  }
}
