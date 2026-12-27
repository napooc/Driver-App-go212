import 'package:material_ui/material_ui.dart';

class AppColors {
  AppColors._();

  // ── GO212 Brand Core ──
  static const Color primary      = Color(0xFF00A846); // GO212 vert officiel
  static const Color primaryDark  = Color(0xFF007832); // vert foncé premium
  static const Color primaryDeep  = Color(0xFF005225); // fond sombre profond
  static const Color primaryLight = Color(0xFF34D472); // vert lumineux
  static const Color primaryGlow  = Color(0xFF00FF7F); // vert glow effect

  // ── Premium Whites & Beiges ──
  static const Color surface      = Color(0xFFFFFFFF);
  static const Color surfaceWarm  = Color(0xFFFDFAF5); // blanc cassé warm
  static const Color background   = Color(0xFFF6F3ED); // beige sable très doux
  static const Color sandLight    = Color(0xFFFFF8EE); // sable clair
  static const Color sandMid      = Color(0xFFEDE8DD); // sable moyen
  static const Color sandDark     = Color(0xFFD4C9B0); // sable doré

  // ── Premium Gold Accents ──
  static const Color gold         = Color(0xFFD4AF37); // or marocain
  static const Color goldLight    = Color(0xFFEDD983); // or clair
  static const Color goldDark     = Color(0xFF9E7C00); // or foncé

  // ── Typography ──
  static const Color text         = Color(0xFF0F1B12); // quasi-noir chaud
  static const Color textStrong   = Color(0xFF1A2E1E); // texte fort
  static const Color textSecondary= Color(0xFF5A6E5E); // secondaire naturel
  static const Color textHint     = Color(0xFF9AB09D); // hint discret
  static const Color textOnDark   = Color(0xFFF0F7F2); // texte sur fond sombre

  // ── Utility ──
  static const Color divider      = Color(0xFFE8E3D8); // diviseur beige
  static const Color dividerGreen = Color(0xFFCCEED8); // diviseur vert doux
  static const Color overlay      = Color(0x80000000); // overlay modal

  // ── Status ──
  static const Color success      = Color(0xFF22C55E);
  static const Color danger       = Color(0xFFE63946);
  static const Color warning      = Color(0xFFF4A261);
  static const Color info         = Color(0xFF2563EB);

  // ── Services GO212 ──
  static const Color goRide       = Color(0xFF00A846);
  static const Color goBike       = Color(0xFF059669);
  static const Color goWash       = Color(0xFF0284C7);
  static const Color goSend       = Color(0xFFD97706);
  static const Color goClean      = Color(0xFF7C3AED);
  static const Color goEat        = Color(0xFFE65100);

  // ── Gradients ──
  static const LinearGradient gradientPrimary = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFF00C853), Color(0xFF00A846), Color(0xFF007832)],
  );
  static const LinearGradient gradientPrimaryDeep = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFF005225), Color(0xFF003D1C)],
  );
  static const LinearGradient gradientGold = LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [Color(0xFFEDD983), Color(0xFFD4AF37), Color(0xFF9E7C00)],
  );
  static const LinearGradient gradientSand = LinearGradient(
    begin: Alignment.topCenter, end: Alignment.bottomCenter,
    colors: [Color(0xFFFFF8EE), Color(0xFFF6F3ED)],
  );
}
