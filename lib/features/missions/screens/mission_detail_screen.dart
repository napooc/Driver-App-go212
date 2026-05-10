import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/features/missions/models/mission_model.dart';
import 'package:driver_app/features/missions/screens/live_tracking_screen.dart';
import 'package:driver_app/features/missions/screens/chat_screen.dart';
import 'package:intl/intl.dart';

class MissionDetailScreen extends StatefulWidget {
  final Mission mission;
  const MissionDetailScreen({super.key, required this.mission});

  @override
  State<MissionDetailScreen> createState() => _MissionDetailScreenState();
}

class _MissionDetailScreenState extends State<MissionDetailScreen> {
  late Mission mission;

  @override
  void initState() {
    super.initState();
    mission = widget.mission;
  }

  void _updateStatus(MissionStatus newStatus) {
    setState(() {
      mission.status = newStatus;
      if (newStatus == MissionStatus.active) {
        mission.currentStep = DeliveryStep.accepted;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Mission mise à jour : ${newStatus.label}'),
        backgroundColor: newStatus.color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: CustomScrollView(
        slivers: [
          // ── App bar ──
          SliverAppBar(
            expandedHeight: 180,
            pinned: true,
            backgroundColor: mission.type.color,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [mission.type.color, mission.type.color.withOpacity(0.7)],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(top: -30, right: -30, child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(0.08)))),
                    Positioned(bottom: -40, left: -20, child: Container(width: 120, height: 120, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(0.05)))),
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 40),
                          Container(
                            width: 56, height: 56,
                            decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(16)),
                            child: Icon(mission.type.icon, color: Colors.white, size: 28),
                          ),
                          const SizedBox(height: 10),
                          Text(mission.type.label, style: const TextStyle(fontFamily: 'Inter', fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
                            child: Text(mission.status.label, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Price banner ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [AppTheme.primaryGreen, AppTheme.primaryGreenDark]),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: AppTheme.elevatedShadow,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Montant', style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: Colors.white70)),
                        Text('${mission.price.toStringAsFixed(0)} DH', style: const TextStyle(fontFamily: 'Inter', fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ── Client info ──
                  _SectionCard(
                    title: 'Client',
                    icon: Icons.person_rounded,
                    children: [
                      _InfoRow(icon: Icons.person_outline_rounded, label: 'Nom', value: mission.clientName),
                      const Divider(height: 20, color: AppTheme.divider),
                      _InfoRow(icon: Icons.phone_outlined, label: 'Téléphone', value: mission.clientPhone),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ── Route info ──
                  _SectionCard(
                    title: 'Itinéraire',
                    icon: Icons.route_rounded,
                    children: [
                      _RoutePoint(icon: Icons.radio_button_on_rounded, color: AppTheme.primaryGreen, label: 'Départ', address: mission.pickupAddress),
                      Padding(padding: const EdgeInsets.only(left: 11), child: Container(width: 2, height: 24, color: AppTheme.divider)),
                      _RoutePoint(icon: Icons.location_on_rounded, color: AppTheme.statusRefused, label: 'Destination', address: mission.destinationAddress),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ── Time info ──
                  _SectionCard(
                    title: 'Horaire',
                    icon: Icons.schedule_rounded,
                    children: [
                      _InfoRow(icon: Icons.calendar_today_rounded, label: 'Date', value: DateFormat('EEEE dd MMMM yyyy', 'fr_FR').format(mission.scheduledTime)),
                      const Divider(height: 20, color: AppTheme.divider),
                      _InfoRow(icon: Icons.access_time_rounded, label: 'Heure', value: DateFormat('HH:mm').format(mission.scheduledTime)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // ── Contact buttons ──
                  if (mission.status == MissionStatus.active || mission.status == MissionStatus.pending)
                    Row(
                      children: [
                        Expanded(child: _ActionButton(icon: Icons.phone_rounded, label: 'Appeler', color: AppTheme.primaryGreen, onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Appel vers ${mission.clientPhone}...'), backgroundColor: AppTheme.primaryGreen, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
                        })),
                        const SizedBox(width: 12),
                        Expanded(child: _ActionButton(icon: Icons.chat_bubble_rounded, label: 'Message', color: AppTheme.statusActive, onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(mission: mission)));
                        })),
                      ],
                    ),

                  // ── Live tracking button for active missions ──
                  if (mission.status == MissionStatus.active) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => LiveTrackingScreen(mission: mission)));
                          setState(() {});
                        },
                        icon: const Icon(Icons.navigation_rounded),
                        label: const Text('Suivre en direct'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // ── Mission action buttons ──
                  _buildMissionActions(),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionActions() {
    switch (mission.status) {
      case MissionStatus.pending:
        return Column(children: [
          SizedBox(width: double.infinity, height: 54, child: ElevatedButton.icon(
            onPressed: () => _updateStatus(MissionStatus.active),
            icon: const Icon(Icons.check_circle_rounded),
            label: const Text('Accepter la mission'),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryGreen, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          )),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity, height: 54, child: OutlinedButton.icon(
            onPressed: () => _updateStatus(MissionStatus.refused),
            icon: const Icon(Icons.cancel_rounded),
            label: const Text('Refuser'),
            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.statusRefused, side: const BorderSide(color: AppTheme.statusRefused, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          )),
        ]);
      case MissionStatus.active:
        return const SizedBox.shrink();
      case MissionStatus.completed:
        return Container(
          width: double.infinity, padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppTheme.statusCompleted.withOpacity(0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppTheme.statusCompleted.withOpacity(0.3))),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.check_circle_rounded, color: AppTheme.statusCompleted, size: 22), SizedBox(width: 8),
            Text('Mission terminée', style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.statusCompleted)),
          ]),
        );
      case MissionStatus.refused:
        return Container(
          width: double.infinity, padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppTheme.statusRefused.withOpacity(0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppTheme.statusRefused.withOpacity(0.3))),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.cancel_rounded, color: AppTheme.statusRefused, size: 22), SizedBox(width: 8),
            Text('Mission refusée', style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.statusRefused)),
          ]),
        );
    }
  }
}

// ── Helpers ──
class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  const _SectionCard({required this.title, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: AppTheme.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 18, color: AppTheme.primaryGreen), const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        ]),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 18, color: AppTheme.textHint), const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.textHint)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary)),
      ]),
    ]);
  }
}

class _RoutePoint extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String address;
  const _RoutePoint({required this.icon, required this.color, required this.label, required this.address});

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 22, color: color), const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.textHint, fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(address, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500, color: AppTheme.textPrimary)),
      ])),
    ]);
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionButton({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withOpacity(0.2))),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: color, size: 20), const SizedBox(width: 8),
            Text(label, style: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: color)),
          ]),
        ),
      ),
    );
  }
}
