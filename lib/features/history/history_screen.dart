import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/features/missions/mission_details_screen.dart';
import 'package:intl/intl.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;
  String _filter = 'Toutes';

  @override
  void initState() { super.initState(); _tab = TabController(length: 3, vsync: this); }
  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final done = DriverStore.instance.missions
        .where((m) => m.status == MissionStatus.completed).toList()
      ..sort((a, b) => b.scheduledTime.compareTo(a.scheduledTime));
    final total = done.fold<double>(0, (s, m) => s + m.price);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Premium header ──
          Container(
            decoration: const BoxDecoration(
              gradient: AppColors.gradientPrimary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Historique', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                        Text('Vos missions terminées', style: GoogleFonts.inter(fontSize: 13, color: Colors.white.withOpacity(0.75))),
                      ]),
                    ]),
                    const SizedBox(height: 20),
                    // Stat cards row
                    Row(children: [
                      _HistStat('${done.length}', 'Courses', Icons.check_circle_rounded),
                      const SizedBox(width: 10),
                      _HistStat('${total.toStringAsFixed(0)} MAD', 'Gagnés', Icons.payments_rounded),
                      const SizedBox(width: 10),
                      _HistStat('${DriverStore.instance.driverRating}★', 'Ma note', Icons.star_rounded),
                    ]),
                  ],
                ),
              ),
            ),
          ),

          // ── Body ──
          Expanded(
            child: done.isEmpty
              ? _EmptyHistory()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  itemCount: done.length,
                  itemBuilder: (_, i) {
                    final m = done[i];
                    // Date separator
                    final isNewDay = i == 0 || !_sameDay(done[i - 1].scheduledTime, m.scheduledTime);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isNewDay) Padding(
                          padding: EdgeInsets.only(bottom: 10, top: i == 0 ? 0.0 : 18.0),
                          child: Row(children: [
                            Text(_dateLabel(m.scheduledTime), style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                            const SizedBox(width: 10),
                            Expanded(child: Container(height: 1, color: AppColors.divider)),
                          ]),
                        ),
                        _HistoryCard(mission: m, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MissionDetailsScreen(mission: m)))),
                      ],
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) => a.day == b.day && a.month == b.month && a.year == b.year;
  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return 'Aujourd\'hui';
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Hier';
    return DateFormat('EEEE d MMMM', 'fr_FR').format(d);
  }
}

class _HistStat extends StatelessWidget {
  final String value, label; final IconData icon;
  const _HistStat(this.value, this.label, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
    decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(16)),
    child: Column(children: [
      Icon(icon, color: Colors.white, size: 20),
      const SizedBox(height: 6),
      Text(value, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
      Text(label, style: GoogleFonts.inter(fontSize: 10, color: Colors.white.withOpacity(0.8))),
    ]),
  ));
}

class _HistoryCard extends StatelessWidget {
  final Mission mission; final VoidCallback onTap;
  const _HistoryCard({required this.mission, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final m = mission;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.05), blurRadius: 14, offset: const Offset(0, 5))],
        ),
        child: Row(children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [m.service.color, m.service.color.withOpacity(0.7)]),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [BoxShadow(color: m.service.color.withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: Icon(m.service.icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.clientName, style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            const SizedBox(height: 3),
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: m.service.color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                child: Text(m.service.label, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: m.service.color))),
              const SizedBox(width: 8),
              Text(DateFormat('HH:mm').format(m.scheduledTime), style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint)),
              const SizedBox(width: 6),
              Text('· ${m.distance} km', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint)),
            ]),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('+${m.price.toStringAsFixed(0)} MAD', style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.primary)),
            const SizedBox(height: 4),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: AppColors.success.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.check_rounded, size: 11, color: AppColors.success),
                const SizedBox(width: 3),
                Text('Livré', style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.success)),
              ])),
          ]),
        ]),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Container(width: 80, height: 80, decoration: BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle),
      child: const Icon(Icons.history_rounded, color: Colors.white, size: 38)),
    const SizedBox(height: 20),
    Text('Aucune course terminée', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
    const SizedBox(height: 8),
    Text('Votre historique de livraisons\napparaîtra ici', textAlign: TextAlign.center,
      style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
  ]));
}
