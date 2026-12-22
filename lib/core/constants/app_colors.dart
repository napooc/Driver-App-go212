import 'package:flutter/material.dart';

abstract final class AppColors {
  static const primary = Color(0xFF15803D),
      primaryDark = Color(0xFF166534),
      softGreen = Color(0xFFEAF5ED);
  static const background = Color(0xFFF6F7F6),
      surface = Color(0xFFFFFFFF),
      text = Color(0xFF171717),
      textSecondary = Color(0xFF6B7280),
      border = Color(0xFFE5E7EB),
      error = Color(0xFFDC2626);
  static const divider = border,
      dividerGreen = softGreen,
      textHint = textSecondary,
      textStrong = text,
      textOnDark = surface;
  static const success = primary,
      danger = error,
      warning = Color(0xFF92400E),
      info = primaryDark,
      overlay = Color(0x66000000);
  static const goRide = primary,
      goBike = primary,
      goWash = primary,
      goSend = primary,
      goClean = primary;
  static const primaryDeep = primaryDark,
      primaryLight = softGreen,
      primaryGlow = softGreen,
      surfaceWarm = surface,
      sandLight = background,
      sandMid = border,
      sandDark = textSecondary,
      gold = primary,
      goldDark = primaryDark,
      goldLight = softGreen;
  static const gradientPrimary = LinearGradient(colors: [primary, primary]),
      gradientPrimaryDeep = LinearGradient(colors: [primaryDark, primaryDark]),
      gradientGold = gradientPrimary,
      gradientSand = LinearGradient(colors: [background, background]);
}
