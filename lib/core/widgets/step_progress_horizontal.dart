import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';

class StepProgressHorizontal extends StatelessWidget {
  final DeliveryStep currentStep;

  const StepProgressHorizontal({super.key, required this.currentStep});

  @override
  Widget build(BuildContext context) {
    const steps = DeliveryStep.values;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: List.generate(steps.length * 2 - 1, (index) {
              if (index.isOdd) {
                // Divider line between steps
                final stepIndex = index ~/ 2;
                final isDone = stepIndex < currentStep.stepIndex;
                return Expanded(
                  child: Container(
                    height: 3,
                    color: isDone ? AppColors.primary : AppColors.divider,
                  ),
                );
              } else {
                // Step node
                final stepIndex = index ~/ 2;
                final step = steps[stepIndex];
                final isDone = stepIndex < currentStep.stepIndex;
                final isCurrent = step == currentStep;

                return _StepNode(
                  step: step,
                  isDone: isDone,
                  isCurrent: isCurrent,
                );
              }
            }),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: steps.map((step) {
              final isCurrent = step == currentStep;
              final isDone = step.stepIndex <= currentStep.stepIndex;
              return Expanded(
                child: Text(
                  step.label,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                    color: isCurrent
                        ? AppColors.primary
                        : (isDone ? AppColors.text : AppColors.textHint),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _StepNode extends StatefulWidget {
  final DeliveryStep step;
  final bool isDone;
  final bool isCurrent;

  const _StepNode({
    required this.step,
    required this.isDone,
    required this.isCurrent,
  });

  @override
  State<_StepNode> createState() => _StepNodeState();
}

class _StepNodeState extends State<_StepNode> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _scale = Tween<double>(begin: 0.9, end: 1.1).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
    if (widget.isCurrent) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _StepNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrent && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.isCurrent && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget node = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: widget.isDone
            ? AppColors.primary
            : (widget.isCurrent ? AppColors.primary : Colors.white),
        shape: BoxShape.circle,
        border: Border.all(
          color: (widget.isCurrent || widget.isDone) ? AppColors.primary : AppColors.divider,
          width: 2,
        ),
        boxShadow: widget.isCurrent
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.3),
                  blurRadius: 8,
                  spreadRadius: 2,
                )
              ]
            : null,
      ),
      child: Center(
        child: widget.isDone
            ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
            : Icon(
                widget.step.icon,
                size: 13,
                color: widget.isCurrent ? Colors.white : AppColors.textHint,
              ),
      ),
    );

    if (widget.isCurrent) {
      return ScaleTransition(scale: _scale, child: node);
    }
    return node;
  }
}
