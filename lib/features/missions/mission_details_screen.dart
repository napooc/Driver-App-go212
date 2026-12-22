import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/features/chat/chat_screen.dart';
import 'package:intl/intl.dart';

class MissionDetailsScreen extends StatefulWidget {
  final Mission mission;
  const MissionDetailsScreen({super.key, required this.mission});
  @override
  State<MissionDetailsScreen> createState() => _MissionDetailsScreenState();
}

class _MissionDetailsScreenState extends State<MissionDetailsScreen> {
  late Mission m;
  @override
  void initState() {
    super.initState();
    m = widget.mission;
  }

  void _accept() {
    setState(() {
      m.status = MissionStatus.active;
      m.currentStep = DeliveryStep.accepted;
      m.acceptedAt = DateTime.now();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('✅ Mission acceptée ! Début du tracking.'),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );

    // Direct transition to live tracking
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: m)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: m.status == MissionStatus.active || m.status == MissionStatus.pending
          ? DriverSheet(Padding(
              padding: const EdgeInsets.all(16),
              child: PrimaryButton(
                  label: m.status == MissionStatus.pending
                      ? 'Accepter la mission'
                      : 'Suivre la mission',
                  onPressed: m.status == MissionStatus.pending
                      ? _accept
                      : () async {
                          await Navigator.push(context,
                              MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: m)));
                          if (mounted) setState(() {});
                        })))
          : null,
      body: CustomScrollView(
        slivers: [
          const SliverAppBar(pinned: true, title: Text('Détails de la mission')),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Service + ID
                  Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pill('${m.service.label} · ${m.status.label}'),
                        SelectableText(m.id,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))
                      ]),
                  const SizedBox(height: 16),
                  // Client card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4))
                        ]),
                    child: Row(children: [
                      Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                              color: m.service.color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(16)),
                          child: Center(
                              child: Text(
                                  m.clientName
                                      .split(' ')
                                      .where((w) => w.isNotEmpty)
                                      .map((w) => w[0])
                                      .take(2)
                                      .join(),
                                  style: GoogleFonts.inter(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: m.service.color)))),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.clientName,
                            style: GoogleFonts.inter(
                                fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
                        Text(m.clientPhone,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      ])),
                      _circleBtn(
                          Icons.phone_rounded,
                          AppColors.primary,
                          () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text('Appel vers ${m.clientPhone}'),
                              backgroundColor: AppColors.primary,
                              behavior: SnackBarBehavior.floating))),
                      const SizedBox(width: 8),
                      _circleBtn(
                          Icons.chat_bubble_rounded,
                          AppColors.info,
                          () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => ChatScreen(mission: m)))),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  // Route card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4))
                        ]),
                    child: Column(children: [
                      _routeRow(Icons.radio_button_checked_rounded, AppColors.primary, 'Départ',
                          m.pickupAddress),
                      Padding(
                          padding: const EdgeInsets.only(left: 11),
                          child: Container(width: 1.5, height: 20, color: AppColors.divider)),
                      _routeRow(Icons.location_on_rounded, AppColors.primaryDark, 'Destination',
                          m.destinationAddress),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  // Details row
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4))
                        ]),
                    child: Column(children: [
                      Row(children: [
                        Expanded(
                            child: _detailItem(
                                'Distance', '${m.distance} km', Icons.straighten_rounded)),
                        Expanded(
                            child: _detailItem('Temps estimé', '${m.estimatedMinutes} min',
                                Icons.schedule_rounded)),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Text(dh(m.price), style: Theme.of(context).textTheme.headlineLarge),
                        const Spacer(),
                        Text(DateFormat('dd/MM/yyyy · HH:mm', 'fr_FR').format(m.scheduledTime),
                            style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  // Steps timeline (if active)
                  if (m.status == MissionStatus.active) ...[
                    Text('Étapes de la mission',
                        style: GoogleFonts.inter(
                            fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
                    const SizedBox(height: 12),
                    ...DeliveryStep.values.map((s) => _stepRow(s, m.currentStep)),
                    const SizedBox(height: 16),
                  ],

                  if (m.status == MissionStatus.completed)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.check_circle_rounded, color: AppColors.success),
                        const SizedBox(width: 8),
                        Text('Mission terminée',
                            style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: AppColors.success)),
                      ]),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circleBtn(IconData icon, Color color, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, size: 20, color: color)));

  Widget _routeRow(IconData icon, Color color, String label, String address) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: GoogleFonts.inter(
                  fontSize: 11, color: AppColors.textHint, fontWeight: FontWeight.w500)),
          Text(address,
              style: GoogleFonts.inter(
                  fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.text)),
        ])),
      ]);

  Widget _detailItem(String label, String value, IconData icon) => Column(children: [
        Icon(icon, size: 20, color: AppColors.textHint),
        const SizedBox(height: 6),
        Text(label, style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
        Text(value,
            style: GoogleFonts.inter(
                fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text)),
      ]);

  Widget _stepRow(DeliveryStep step, DeliveryStep current) {
    final done = step.stepIndex <= current.stepIndex;
    final isCurrent = step == current;
    final time = step == DeliveryStep.accepted
        ? m.acceptedAt
        : step == DeliveryStep.enRoute
            ? m.enRouteAt
            : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
                color: done ? AppColors.primary : AppColors.divider,
                shape: BoxShape.circle,
                border: isCurrent ? Border.all(color: AppColors.primary, width: 2) : null),
            child: Icon(done ? Icons.check_rounded : step.icon,
                size: 14, color: done ? Colors.white : AppColors.textHint)),
        const SizedBox(width: 12),
        Expanded(
            child: Text(step.label,
                style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                    color: done ? AppColors.text : AppColors.textHint))),
        if (time != null)
          Text(DateFormat('HH:mm').format(time),
              style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
      ]),
    );
  }
}
