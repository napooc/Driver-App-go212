import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/features/missions/models/mission_model.dart';
import 'package:driver_app/features/missions/screens/chat_screen.dart';
import 'dart:math';

class LiveTrackingScreen extends StatefulWidget {
  final Mission mission;
  const LiveTrackingScreen({super.key, required this.mission});

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen>
    with TickerProviderStateMixin {
  late Mission mission;
  late AnimationController _pulseController;
  late AnimationController _mapAnimController;

  @override
  void initState() {
    super.initState();
    mission = widget.mission;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _mapAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _mapAnimController.dispose();
    super.dispose();
  }

  void _advanceStep() {
    setState(() {
      switch (mission.currentStep) {
        case DeliveryStep.accepted:
          mission.currentStep = DeliveryStep.enRoute;
          mission.estimatedMinutes = 18;
          break;
        case DeliveryStep.enRoute:
          mission.currentStep = DeliveryStep.arrived;
          mission.estimatedMinutes = 2;
          break;
        case DeliveryStep.arrived:
          mission.currentStep = DeliveryStep.delivered;
          mission.estimatedMinutes = 0;
          mission.status = MissionStatus.completed;
          break;
        case DeliveryStep.delivered:
          break;
      }
    });

    if (mission.currentStep == DeliveryStep.delivered) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('✅ Mission terminée avec succès !'),
          backgroundColor: AppTheme.statusCompleted,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: CustomScrollView(
        slivers: [
          // ── App Bar ──
          SliverAppBar(
            pinned: true,
            elevation: 0,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.arrow_back_rounded,
                      color: AppTheme.textPrimary, size: 20),
                ),
              ),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Suivi en direct',
                    style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary)),
                Text('Mission ${mission.id}',
                    style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        color: AppTheme.textSecondary)),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: mission.currentStep == DeliveryStep.delivered
                            ? AppTheme.statusCompleted.withOpacity(0.1)
                            : AppTheme.primaryGreen.withOpacity(
                                0.08 + 0.07 * _pulseController.value),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: mission.currentStep == DeliveryStep.delivered
                              ? AppTheme.statusCompleted.withOpacity(0.3)
                              : AppTheme.primaryGreen.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: mission.currentStep ==
                                      DeliveryStep.delivered
                                  ? AppTheme.statusCompleted
                                  : AppTheme.primaryGreen,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            mission.currentStep == DeliveryStep.delivered
                                ? 'Livré'
                                : 'En direct',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: mission.currentStep ==
                                      DeliveryStep.delivered
                                  ? AppTheme.statusCompleted
                                  : AppTheme.primaryGreen,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          SliverToBoxAdapter(
            child: Column(
              children: [
                // ── Delivery Stepper ──
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: _DeliveryStepIndicator(
                      currentStep: mission.currentStep),
                ),

                // ── Simulated Map ──
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  height: 220,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F4F0),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      children: [
                        CustomPaint(
                          size: const Size(double.infinity, 220),
                          painter: _MapPainter(
                            progress: mission.currentStep.index / 3.0,
                          ),
                        ),
                        // "Ouvrir Maps" button
                        Positioned(
                          bottom: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.open_in_new_rounded,
                                    size: 14,
                                    color: AppTheme.primaryGreen),
                                const SizedBox(width: 4),
                                const Text('Ouvrir Maps',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.primaryGreen,
                                    )),
                              ],
                            ),
                          ),
                        ),
                        // ETA chip
                        if (mission.estimatedMinutes > 0)
                          Positioned(
                            bottom: 12,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.1),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.schedule_rounded,
                                        size: 16,
                                        color: AppTheme.textSecondary),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Arrivée dans ${mission.estimatedMinutes} min',
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Client Card ──
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  mission.type.color,
                                  mission.type.color.withOpacity(0.7)
                                ],
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(
                              child: Text(
                                mission.clientName
                                    .split(' ')
                                    .map((w) => w[0])
                                    .take(2)
                                    .join(),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(mission.clientName,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    )),
                                const SizedBox(height: 3),
                                Text(mission.clientPhone,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      color: AppTheme.textSecondary,
                                    )),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryGreen.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${mission.price.toStringAsFixed(0)} DH',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      // Call + Message buttons
                      Row(
                        children: [
                          Expanded(
                            child: _ContactButton(
                              icon: Icons.phone_rounded,
                              label: 'Appeler',
                              color: AppTheme.primaryGreen,
                              onTap: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'Appel vers ${mission.clientPhone}...'),
                                    backgroundColor: AppTheme.primaryGreen,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ContactButton(
                              icon: Icons.chat_bubble_rounded,
                              label: 'Message',
                              color: AppTheme.statusActive,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ChatScreen(mission: mission),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Route Info ──
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: Column(
                    children: [
                      _RouteItem(
                        icon: Icons.radio_button_on_rounded,
                        color: AppTheme.primaryGreen,
                        label: 'Départ',
                        address: mission.pickupAddress,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 11),
                        child: Container(
                            width: 2, height: 24, color: AppTheme.divider),
                      ),
                      _RouteItem(
                        icon: Icons.location_on_rounded,
                        color: AppTheme.statusRefused,
                        label: 'Destination',
                        address: mission.destinationAddress,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // ── Action Button ──
                if (mission.currentStep != DeliveryStep.delivered)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _advanceStep,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _getActionColor(),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(_getActionIcon(), size: 22),
                            const SizedBox(width: 10),
                            Text(
                              _getActionLabel(),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                if (mission.currentStep == DeliveryStep.delivered)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.statusCompleted.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: AppTheme.statusCompleted.withOpacity(0.3)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: AppTheme.statusCompleted, size: 24),
                        SizedBox(width: 10),
                        Text('Mission terminée avec succès',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.statusCompleted,
                            )),
                      ],
                    ),
                  ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getActionLabel() {
    switch (mission.currentStep) {
      case DeliveryStep.accepted:
        return 'Démarrer la course';
      case DeliveryStep.enRoute:
        return 'Je suis arrivé';
      case DeliveryStep.arrived:
        return 'Marquer comme livré';
      case DeliveryStep.delivered:
        return 'Terminé';
    }
  }

  IconData _getActionIcon() {
    switch (mission.currentStep) {
      case DeliveryStep.accepted:
        return Icons.play_arrow_rounded;
      case DeliveryStep.enRoute:
        return Icons.place_rounded;
      case DeliveryStep.arrived:
        return Icons.check_circle_rounded;
      case DeliveryStep.delivered:
        return Icons.verified_rounded;
    }
  }

  Color _getActionColor() {
    switch (mission.currentStep) {
      case DeliveryStep.accepted:
        return AppTheme.primaryGreen;
      case DeliveryStep.enRoute:
        return AppTheme.statusActive;
      case DeliveryStep.arrived:
        return AppTheme.statusCompleted;
      case DeliveryStep.delivered:
        return AppTheme.statusCompleted;
    }
  }
}

// ── Delivery Step Indicator ──────────────────────────────────
class _DeliveryStepIndicator extends StatelessWidget {
  final DeliveryStep currentStep;
  const _DeliveryStepIndicator({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    final steps = DeliveryStep.values;
    return Row(
      children: List.generate(steps.length * 2 - 1, (i) {
        if (i.isOdd) {
          final prevDone = steps[i ~/ 2].index <= currentStep.index;
          return Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: prevDone
                    ? AppTheme.primaryGreen
                    : AppTheme.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }
        final step = steps[i ~/ 2];
        final isActive = step.index <= currentStep.index;
        final isCurrent = step == currentStep;
        return Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: isCurrent ? 40 : 32,
              height: isCurrent ? 40 : 32,
              decoration: BoxDecoration(
                color: isActive
                    ? AppTheme.primaryGreen
                    : AppTheme.backgroundLight,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive
                      ? AppTheme.primaryGreen
                      : AppTheme.divider,
                  width: 2,
                ),
                boxShadow: isCurrent
                    ? [
                        BoxShadow(
                          color: AppTheme.primaryGreen.withOpacity(0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        )
                      ]
                    : [],
              ),
              child: Icon(
                step.icon,
                size: isCurrent ? 20 : 16,
                color: isActive ? Colors.white : AppTheme.textHint,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              step.label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                color: isActive ? AppTheme.primaryGreen : AppTheme.textHint,
              ),
            ),
          ],
        );
      }),
    );
  }
}

// ── Simulated Map Painter ────────────────────────────────────
class _MapPainter extends CustomPainter {
  final double progress;
  _MapPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFFE8F5E9);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    // Grid streets
    final streetPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;

    for (double y = 30; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), streetPaint);
    }
    for (double x = 30; x < size.width; x += 50) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), streetPaint);
    }

    // Block fills
    final blockPaint = Paint()..color = const Color(0xFFD5EDDA);
    for (double y = 35; y < size.height - 40; y += 40) {
      for (double x = 35; x < size.width - 50; x += 50) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, 42, 32), const Radius.circular(4)),
          blockPaint,
        );
      }
    }

    // Route path (dashed)
    final routePaint = Paint()
      ..color = AppTheme.primaryGreen
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final startP = Offset(size.width * 0.2, size.height * 0.75);
    final endP = Offset(size.width * 0.8, size.height * 0.25);
    final controlP = Offset(size.width * 0.5, size.height * 0.4);

    final path = Path()
      ..moveTo(startP.dx, startP.dy)
      ..quadraticBezierTo(controlP.dx, controlP.dy, endP.dx, endP.dy);

    _drawDashedPath(canvas, path, routePaint);

    // Driver position (moving along path)
    final driverPos = _getPointOnPath(startP, controlP, endP, progress);
    canvas.drawCircle(
        driverPos, 8, Paint()..color = AppTheme.primaryGreen);
    canvas.drawCircle(driverPos, 5, Paint()..color = Colors.white);

    // Client marker
    final markerPaint = Paint()..color = AppTheme.statusRefused;
    canvas.drawCircle(endP, 10, markerPaint);
    canvas.drawCircle(endP, 6, Paint()..color = Colors.white);

    // Labels
    final driverLabel = TextPainter(
      text: const TextSpan(
          text: 'Vous',
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary)),
      textDirection: TextDirection.ltr,
    )..layout();
    driverLabel.paint(canvas, Offset(driverPos.dx + 12, driverPos.dy - 6));

    final clientLabel = TextPainter(
      text: const TextSpan(
          text: 'Client',
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary)),
      textDirection: TextDirection.ltr,
    )..layout();
    clientLabel.paint(canvas, Offset(endP.dx - 30, endP.dy - 20));
  }

  Offset _getPointOnPath(Offset start, Offset control, Offset end, double t) {
    final x = pow(1 - t, 2) * start.dx +
        2 * (1 - t) * t * control.dx +
        pow(t, 2) * end.dx;
    final y = pow(1 - t, 2) * start.dy +
        2 * (1 - t) * t * control.dy +
        pow(t, 2) * end.dy;
    return Offset(x.toDouble(), y.toDouble());
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        final end = (distance + 8).clamp(0.0, metric.length);
        final extracted = metric.extractPath(distance, end);
        canvas.drawPath(extracted, paint);
        distance += 16;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// ── Contact Button ───────────────────────────────────────────
class _ContactButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ContactButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Route Item ───────────────────────────────────────────────
class _RouteItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String address;

  const _RouteItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.address,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: AppTheme.textHint,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 3),
              Text(address,
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary)),
            ],
          ),
        ),
      ],
    );
  }
}
