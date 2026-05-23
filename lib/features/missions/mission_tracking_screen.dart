import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/features/chat/chat_screen.dart';
import 'package:driver_app/features/missions/navigation_map_screen.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';

class MissionTrackingScreen extends StatefulWidget {
  final Mission mission;
  const MissionTrackingScreen({super.key, required this.mission});
  @override
  State<MissionTrackingScreen> createState() => _MissionTrackingScreenState();
}

class _MissionTrackingScreenState extends State<MissionTrackingScreen> with TickerProviderStateMixin {
  late Mission m;
  late AnimationController _pulseCtrl, _stepCtrl;

  @override
  void initState() {
    super.initState();
    m = widget.mission;
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _stepCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _stepCtrl.forward();
  }

  @override
  void dispose() { _pulseCtrl.dispose(); _stepCtrl.dispose(); super.dispose(); }

  void _advance() {
    _stepCtrl.reverse().then((_) {
      setState(() {
        switch (m.currentStep) {
          case DeliveryStep.accepted:  m.currentStep = DeliveryStep.enRoute; m.enRouteAt = DateTime.now(); m.estimatedMinutes = 14; break;
          case DeliveryStep.enRoute:   m.currentStep = DeliveryStep.arrived; m.estimatedMinutes = 2; break;
          case DeliveryStep.arrived:   m.currentStep = DeliveryStep.delivered; m.estimatedMinutes = 0; m.status = MissionStatus.completed; break;
          case DeliveryStep.delivered: break;
        }
      });
      _stepCtrl.forward();
      if (m.currentStep == DeliveryStep.delivered) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [const Icon(Icons.check_circle_rounded, color: Colors.white), const SizedBox(width: 10),
            Text('Mission terminée ! +${m.price.toStringAsFixed(0)} MAD 🎉', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, color: Colors.white))]),
          backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))));
      }
    });
  }

  LatLng get _driverPos {
    final pct = m.currentStep.stepIndex / 3.0;
    final route = CasablancaRoutes.ainDiabToMaarif;
    final idx = (pct * (route.length - 1)).floor().clamp(0, route.length - 2);
    final t = (pct * (route.length - 1)) - idx;
    return LatLng(route[idx].latitude + (route[idx + 1].latitude - route[idx].latitude) * t,
        route[idx].longitude + (route[idx + 1].longitude - route[idx].longitude) * t);
  }

  String get _btnLabel => switch (m.currentStep) {
        DeliveryStep.accepted  => 'Démarrer le trajet',
        DeliveryStep.enRoute   => 'Je suis arrivé au point',
        DeliveryStep.arrived   => 'Marquer comme livré ✓',
        DeliveryStep.delivered => 'Mission terminée',
      };

  Color get _btnColor => switch (m.currentStep) {
        DeliveryStep.accepted  => AppColors.primary,
        DeliveryStep.enRoute   => AppColors.info,
        DeliveryStep.arrived   => AppColors.success,
        DeliveryStep.delivered => AppColors.success,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // ── Map area (top 42%) ──
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.42,
            child: Stack(children: [
              // Map
              Positioned.fill(child: MapWidget(
                driverPosition: _driverPos,
                destination: CasablancaRoutes.maarif,
                routePoints: CasablancaRoutes.ainDiabToMaarif,
                zoom: 14.2, showControls: true,
              )),

              // Back button
              Positioned(top: MediaQuery.of(context).padding.top + 10, left: 16,
                child: GestureDetector(onTap: () => Navigator.pop(context),
                  child: Container(width: 44, height: 44,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.12), blurRadius: 12)]),
                    child: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.text)))),

              // Live status badge
              Positioned(top: MediaQuery.of(context).padding.top + 10, right: 16,
                child: AnimatedBuilder(animation: _pulseCtrl, builder: (_, __) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: m.currentStep == DeliveryStep.delivered ? const LinearGradient(colors: [AppColors.success, Color(0xFF16A34A)]) : AppColors.gradientPrimary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: (m.currentStep == DeliveryStep.delivered ? AppColors.success : AppColors.primary).withOpacity(0.3 + 0.2 * _pulseCtrl.value), blurRadius: 12)],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(m.currentStep == DeliveryStep.delivered ? 'Livré !' : 'En direct',
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                  ]),
                ))),

              // ETA/Distance chip
              if (m.estimatedMinutes > 0) Positioned(bottom: 14, left: 0, right: 0, child: Center(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.1), blurRadius: 14)]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.schedule_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text('${m.estimatedMinutes} min', style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700)),
                  Container(width: 1, height: 16, margin: const EdgeInsets.symmetric(horizontal: 12), color: AppColors.divider),
                  const Icon(Icons.straighten_rounded, size: 16, color: AppColors.textHint),
                  const SizedBox(width: 6),
                  Text('${m.distance} km', style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
              ))),

              // Waze mode button
              if (m.currentStep != DeliveryStep.delivered) Positioned(bottom: 14, right: 14, child: GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NavigationMapScreen(mission: m))),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10)],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.navigation_rounded, color: Color(0xFF00FF66), size: 18),
                    const SizedBox(width: 6),
                    Text('Waze', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.white)),
                  ]),
                ),
              )),
            ]),
          ),

          // ── Step Progress Horizontal ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: _HorizontalSteps(currentStep: m.currentStep),
          ),

          // ── Bottom info card ──
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 16, offset: const Offset(0, 4))],
              ),
              child: FadeTransition(
                opacity: _stepCtrl,
                child: Column(
                  children: [
                    // Client info
                    Row(children: [
                      Container(
                        width: 50, height: 50,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [m.service.color, m.service.color.withOpacity(0.7)]),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(child: Text(m.clientName.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join(),
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.clientName, style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
                        Row(children: [const Icon(Icons.star_rounded, size: 13, color: AppColors.gold), Text(' 4.9 · ${m.service.label}', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary))]),
                      ])),
                      // Quick actions
                      GestureDetector(
                        onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Appel → ${m.clientPhone}'), backgroundColor: AppColors.primary, behavior: SnackBarBehavior.floating)),
                        child: Container(width: 40, height: 40, decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.phone_rounded, color: AppColors.primary, size: 18)),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(mission: m))),
                        child: Container(width: 40, height: 40, decoration: BoxDecoration(color: AppColors.info.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.chat_bubble_rounded, color: AppColors.info, size: 18)),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    const Divider(color: AppColors.divider, height: 1),
                    const SizedBox(height: 14),
                    // Route
                    _TrackRow(Icons.radio_button_checked_rounded, AppColors.primary, 'DÉPART', m.pickupAddress),
                    Padding(padding: const EdgeInsets.only(left: 9), child: Container(width: 1.5, height: 14, decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [AppColors.primary.withOpacity(0.6), AppColors.danger.withOpacity(0.6)], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                    _TrackRow(Icons.location_on_rounded, AppColors.danger, 'DESTINATION', m.destinationAddress),
                    const Spacer(),
                    // Price + action
                    Row(children: [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('GAIN', style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textHint, letterSpacing: 0.5)),
                        Text('${m.price.toStringAsFixed(0)} MAD', style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.w900, color: AppColors.primary)),
                      ]),
                      const SizedBox(width: 16),
                      Expanded(
                        child: m.currentStep != DeliveryStep.delivered
                          ? SizedBox(height: 52, child: ElevatedButton(
                              onPressed: _advance,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _btnColor,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                elevation: 4, shadowColor: _btnColor.withOpacity(0.4),
                              ),
                              child: Text(_btnLabel, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                            ))
                          : Container(
                              height: 52, padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppColors.success, Color(0xFF16A34A)]), borderRadius: BorderRadius.circular(16)),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20), const SizedBox(width: 8),
                                Text('Terminée ✓', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white)),
                              ])),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Horizontal step progress with animation ──
class _HorizontalSteps extends StatelessWidget {
  final DeliveryStep currentStep;
  const _HorizontalSteps({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Row(children: List.generate(DeliveryStep.values.length * 2 - 1, (i) {
        if (i.isOdd) {
          final stepIdx = i ~/ 2;
          final done = stepIdx < currentStep.stepIndex;
          return Expanded(child: Container(height: 2.5, decoration: BoxDecoration(
            gradient: done ? AppColors.gradientPrimary : null,
            color: done ? null : AppColors.divider,
            borderRadius: BorderRadius.circular(2),
          )));
        } else {
          final step = DeliveryStep.values[i ~/ 2];
          final done = step.stepIndex < currentStep.stepIndex;
          final isCurrent = step == currentStep;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(duration: const Duration(milliseconds: 300),
              width: isCurrent ? 30 : 26, height: isCurrent ? 30 : 26,
              decoration: BoxDecoration(
                gradient: (done || isCurrent) ? AppColors.gradientPrimary : null,
                color: (done || isCurrent) ? null : AppColors.background,
                shape: BoxShape.circle,
                border: isCurrent ? null : Border.all(color: done ? AppColors.primary : AppColors.divider, width: 2),
                boxShadow: isCurrent ? [BoxShadow(color: AppColors.primary.withOpacity(0.4), blurRadius: 10, spreadRadius: 1)] : null,
              ),
              child: Icon(done ? Icons.check_rounded : step.icon, size: isCurrent ? 15 : 13,
                color: (done || isCurrent) ? Colors.white : AppColors.textHint)),
            const SizedBox(height: 5),
            Text(step.label, style: GoogleFonts.inter(fontSize: 9, fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
              color: isCurrent ? AppColors.primary : (done ? AppColors.textSecondary : AppColors.textHint))),
          ]);
        }
      })),
    );
  }
}

class _TrackRow extends StatelessWidget {
  final IconData icon; final Color color; final String label, address;
  const _TrackRow(this.icon, this.color, this.label, this.address);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 18, color: color), const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textHint, letterSpacing: 0.5)),
      Text(address, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
    ])),
  ]);
}
