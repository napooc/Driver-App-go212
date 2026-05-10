import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/core/data/mock_data.dart';
import 'package:driver_app/features/missions/models/mission_model.dart';
import 'package:driver_app/features/missions/widgets/mission_card.dart';
import 'package:driver_app/features/missions/screens/live_tracking_screen.dart';
import 'package:driver_app/features/missions/screens/mission_detail_screen.dart';
import 'package:intl/intl.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final activeMissions =
        MockData.missions.where((m) => m.status == MissionStatus.active).toList();
    final pendingMissions =
        MockData.missions.where((m) => m.status == MissionStatus.pending).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundLight,
        body: Column(
          children: [
            // ═══ GREEN HEADER BAR ═══
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF00C16A), Color(0xFF009B52), Color(0xFF007A40)],
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(28),
                  bottomRight: Radius.circular(28),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    children: [
                      // Top row: Logo + Name + Notification
                      Row(
                        children: [
                          // Logo
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.15),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset(
                                'assets/images/logo.png',
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bonjour, ${MockData.driverName} 👋',
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Prêt pour vos missions ?',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    color: Colors.white.withOpacity(0.8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Notification
                          GestureDetector(
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Stack(
                                children: [
                                  const Center(
                                    child: Icon(Icons.notifications_none_rounded,
                                        color: Colors.white, size: 24),
                                  ),
                                  if (pendingMissions.isNotEmpty)
                                    Positioned(
                                      top: 9,
                                      right: 11,
                                      child: Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFF5252),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 1.5),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      // Stats row inside header
                      Row(
                        children: [
                          _HeaderStat(
                            icon: Icons.two_wheeler_rounded,
                            value: '${activeMissions.length + pendingMissions.length}',
                            label: 'Missions',
                          ),
                          const SizedBox(width: 10),
                          _HeaderStat(
                            icon: Icons.star_rounded,
                            value: '${MockData.driverRating}',
                            label: 'Note',
                          ),
                          const SizedBox(width: 10),
                          _HeaderStat(
                            icon: Icons.account_balance_wallet_rounded,
                            value: '${MockData.driverBalance.toStringAsFixed(0)}',
                            label: 'DH',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ═══ CONTENT ═══
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 20, 0, 20),
                children: [
                  // ── Active Mission ──
                  if (activeMissions.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppTheme.primaryGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('MISSION EN COURS',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryGreen,
                                letterSpacing: 1,
                              )),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...activeMissions.map((m) => Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: _ActiveMissionCard(
                            mission: m,
                            onTap: () => _openTracking(m),
                          ),
                        )),
                  ],

                  // ── Pending Missions ──
                  if (pendingMissions.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppTheme.statusPending,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('MISSIONS À VENIR',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textSecondary,
                                letterSpacing: 1,
                              )),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.statusPending.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('${pendingMissions.length}',
                                style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.statusPending)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...pendingMissions.map((m) => Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: MissionCard(
                            mission: m,
                            onTap: () => _openMissionDetail(m),
                            onStatusChanged: () => setState(() {}),
                          ),
                        )),
                  ],

                  // ── Empty state ──
                  if (activeMissions.isEmpty && pendingMissions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 80),
                      child: Column(
                        children: [
                          Container(
                            width: 90,
                            height: 90,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(28),
                            ),
                            child: const Icon(Icons.inbox_rounded,
                                size: 44, color: AppTheme.primaryGreen),
                          ),
                          const SizedBox(height: 20),
                          const Text('Aucune mission',
                              style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary)),
                          const SizedBox(height: 6),
                          const Text('Vos nouvelles missions apparaîtront ici',
                              style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 14,
                                  color: AppTheme.textSecondary)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openTracking(Mission mission) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LiveTrackingScreen(mission: mission)),
    );
    setState(() {});
  }

  void _openMissionDetail(Mission mission) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MissionDetailScreen(mission: mission)),
    );
    setState(() {});
  }
}

// ═══ Header Stat Chip ═══
class _HeaderStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _HeaderStat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Colors.white.withOpacity(0.85)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  Text(label,
                      style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          color: Colors.white.withOpacity(0.7))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══ Active Mission Card (Premium Green) ═══
class _ActiveMissionCard extends StatelessWidget {
  final Mission mission;
  final VoidCallback onTap;
  const _ActiveMissionCard({required this.mission, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF00C16A), Color(0xFF009B52)],
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00B764).withOpacity(0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top: type badge + step badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(mission.type.icon, size: 14, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(mission.type.label,
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(mission.currentStep.label,
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Client row
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      mission.clientName.split(' ').map((w) => w[0]).take(2).join(),
                      style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mission.clientName,
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.location_on_rounded,
                              size: 13, color: Colors.white.withOpacity(0.7)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              mission.destinationAddress,
                              style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  color: Colors.white.withOpacity(0.8)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Text('${mission.price.toStringAsFixed(0)} DH',
                    style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ],
            ),
            const SizedBox(height: 16),
            // Bottom: ETA + follow button
            Row(
              children: [
                if (mission.estimatedMinutes > 0) ...[
                  Icon(Icons.schedule_rounded,
                      size: 14, color: Colors.white.withOpacity(0.75)),
                  const SizedBox(width: 4),
                  Text('~${mission.estimatedMinutes} min',
                      style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withOpacity(0.8))),
                ],
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.navigation_rounded,
                          size: 16, color: AppTheme.primaryGreen),
                      SizedBox(width: 6),
                      Text('Suivre',
                          style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryGreen)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
