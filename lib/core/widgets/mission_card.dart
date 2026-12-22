import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';

/// ── Premium Mission Card redesign ──
class MissionCard extends StatefulWidget {
  final Mission mission;
  final VoidCallback onTap;
  const MissionCard({super.key, required this.mission, required this.onTap});

  @override
  State<MissionCard> createState() => _MissionCardState();
}

class _MissionCardState extends State<MissionCard> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mission;
    return ScaleTransition(
      scale: _scale,
      child: GestureDetector(
        onTapDown: (_) => _ctrl.forward(),
        onTapUp: (_) {
          _ctrl.reverse();
          widget.onTap();
        },
        onTapCancel: () => _ctrl.reverse(),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                  color: AppColors.text.withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 6)),
              BoxShadow(
                  color: m.service.color.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 3)),
            ],
          ),
          child: Column(
            children: [
              // ── Header gradient band ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      m.service.color.withValues(alpha: 0.12),
                      m.service.color.withValues(alpha: 0.03)
                    ],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  children: [
                    // Service Icon
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: [m.service.color, m.service.color.withValues(alpha: 0.7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                              color: m.service.color.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 3))
                        ],
                      ),
                      child: Icon(m.service.icon, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.service.label,
                          style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.text)),
                      Text(
                          m.status == MissionStatus.active
                              ? '● ${m.currentStep.label}'
                              : 'Nouvelle demande',
                          style: GoogleFonts.inter(
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                              color: m.status == MissionStatus.active
                                  ? m.service.color
                                  : AppColors.textSecondary)),
                    ])),
                    // Price badge
                    Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: AppColors.gradientPrimary,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 3))
                          ],
                        ),
                        child: Text(dh(m.price),
                            style:
                                const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                  ],
                ),
              ),
              // ── Body ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  children: [
                    // Client
                    Row(children: [
                      _Avatar(name: m.clientName, color: m.service.color, size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(m.clientName,
                              style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: AppColors.text))),
                    ]),
                    const SizedBox(height: 12),
                    // Route
                    _RoutePreview(pickup: m.pickupAddress, dest: m.destinationAddress),
                    const SizedBox(height: 10),
                    // Footer stats
                    Row(children: [
                      _MiniStat(Icons.straighten_rounded, '${m.distance} km'),
                      const SizedBox(width: 10),
                      _MiniStat(Icons.schedule_rounded, '~${m.estimatedMinutes} min'),
                      const SizedBox(width: 10),
                      const _MiniStat(Icons.payments_rounded, 'Espèces'),
                      const Spacer(),
                      Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.arrow_forward_ios_rounded,
                              size: 13, color: AppColors.primary)),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Avatar widget with initials ──
class _Avatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const _Avatar({required this.name, required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    final initials = name.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
            colors: [color, color.withValues(alpha: 0.7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2))
        ],
      ),
      child: Center(
          child: Text(initials,
              style: GoogleFonts.outfit(
                  color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.35))),
    );
  }
}

// ── Route preview with dot line ──
class _RoutePreview extends StatelessWidget {
  final String pickup, dest;
  const _RoutePreview({required this.pickup, required this.dest});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration:
          BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Row(children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(color: AppColors.primary.withValues(alpha: 0.4), blurRadius: 4)
                  ])),
          const SizedBox(width: 10),
          Expanded(
              child: Text(pickup,
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
        ]),
        Padding(
            padding: const EdgeInsets.only(left: 4.5),
            child: Row(children: [
              Container(
                  width: 1,
                  height: 14,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                    AppColors.primary.withValues(alpha: 0.5),
                    AppColors.danger.withValues(alpha: 0.5)
                  ], begin: Alignment.topCenter, end: Alignment.bottomCenter))),
            ])),
        Row(children: [
          Container(
              width: 10,
              height: 10,
              decoration:
                  BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(
              child: Text(dest,
                  style: GoogleFonts.inter(
                      fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
        ]),
      ]),
    );
  }
}

// ── Mini stat chip ──
class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String text;
  const _MiniStat(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: AppColors.textHint),
        const SizedBox(width: 3),
        Text(text,
            style: GoogleFonts.inter(
                fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
      ]);
}

// ── Public Avatar export ──
class AppAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const AppAvatar({super.key, required this.name, required this.color, required this.size});
  @override
  Widget build(BuildContext context) => _Avatar(name: name, color: color, size: size);
}
