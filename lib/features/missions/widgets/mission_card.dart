import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';
import 'package:driver_app/features/missions/models/mission_model.dart';
import 'package:intl/intl.dart';

class MissionCard extends StatelessWidget {
  final Mission mission;
  final VoidCallback onTap;
  final VoidCallback onStatusChanged;

  const MissionCard({
    super.key,
    required this.mission,
    required this.onTap,
    required this.onStatusChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: AppTheme.cardShadow,
          border: Border(
            left: BorderSide(
              color: mission.type.color,
              width: 4,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top row: type + status ──
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: mission.type.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(mission.type.icon, size: 14, color: mission.type.color),
                      const SizedBox(width: 5),
                      Text(mission.type.label,
                          style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w600, color: mission.type.color)),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: mission.status.backgroundColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(mission.status.label,
                      style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w600, color: mission.status.color)),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ── Client name + price ──
            Row(
              children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: mission.type.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.person_rounded, size: 18, color: mission.type.color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(mission.clientName,
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                ),
                Text('${mission.price.toStringAsFixed(0)} DH',
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.primaryGreen)),
              ],
            ),
            const SizedBox(height: 12),

            // ── Addresses ──
            _AddressRow(icon: Icons.radio_button_on_rounded, iconColor: AppTheme.primaryGreen, text: mission.pickupAddress),
            Padding(
              padding: const EdgeInsets.only(left: 9),
              child: Container(width: 2, height: 14, color: AppTheme.divider),
            ),
            _AddressRow(icon: Icons.location_on_rounded, iconColor: AppTheme.statusRefused, text: mission.destinationAddress),
            const SizedBox(height: 10),

            // ── Bottom: time + arrow ──
            Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 14, color: AppTheme.textHint),
                const SizedBox(width: 5),
                Text(
                  DateFormat('HH:mm · dd MMM', 'fr_FR').format(mission.scheduledTime),
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.textSecondary),
                ),
                const Spacer(),
                Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                    color: AppTheme.backgroundLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: AppTheme.textHint),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String text;
  const _AddressRow({required this.icon, required this.iconColor, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 18, color: iconColor), const SizedBox(width: 8),
      Expanded(child: Text(text, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);
  }
}
