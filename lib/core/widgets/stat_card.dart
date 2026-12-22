import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';

class StatCard extends StatelessWidget {
  final String title, value;
  final String? subtitle;
  final IconData icon;
  final Color? iconColor;
  final Widget? trailing;

  const StatCard(
      {super.key,
      required this.title,
      required this.value,
      this.subtitle,
      required this.icon,
      this.iconColor,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
              const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                  child: Text(value,
                      style: GoogleFonts.inter(
                          fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text))),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: (iconColor ?? AppColors.primary).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: iconColor ?? AppColors.primary),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary))
          ],
        ],
      ),
    );
  }
}
