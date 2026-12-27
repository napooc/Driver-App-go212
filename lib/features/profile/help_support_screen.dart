import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  // ── GO212 Contact Info ─────────────────────────────────────────
  static const String _supportPhone  = '+212660880110'; // go212 main line
  static const String _supportDisplay = '06 60 88 01 10';
  static const String _supportEmail  = 'support@go212.ma';
  static const String _whatsappPhone = '+212660880110';

  Future<void> _call(BuildContext ctx) async {
    final uri = Uri.parse('tel:$_supportPhone');
    try {
      if (!await launchUrl(uri)) throw Exception();
    } catch (_) {
      if (ctx.mounted) _snack(ctx, '❌ Impossible d\'ouvrir le téléphone');
    }
  }

  Future<void> _email(BuildContext ctx) async {
    final uri = Uri.parse('mailto:$_supportEmail');
    try {
      if (!await launchUrl(uri)) throw Exception();
    } catch (_) {
      if (ctx.mounted) _snack(ctx, '❌ Impossible d\'ouvrir le client email');
    }
  }

  Future<void> _whatsapp(BuildContext ctx) async {
    final uri = Uri.parse(
      'https://wa.me/${_whatsappPhone.replaceAll('+', '')}?text=Bonjour%20GO212%20Driver%20Support',
    );
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) throw Exception();
    } catch (_) {
      if (ctx.mounted) _snack(ctx, '❌ WhatsApp non disponible');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.text),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Aide & Support',
          style: GoogleFonts.outfit(
            fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [

          // ── Hero card ──────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF00C853), Color(0xFF007A3D)]),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(
                color: const Color(0xFF00C853).withValues(alpha: 0.25),
                blurRadius: 20, offset: const Offset(0, 8))],
            ),
            child: Column(children: [
              const Icon(Icons.support_agent_rounded, size: 52, color: Colors.white),
              const SizedBox(height: 10),
              Text('Besoin d\'aide ?',
                style: GoogleFonts.outfit(
                  fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
              Text('Notre équipe est disponible 7j/7',
                style: GoogleFonts.inter(fontSize: 13, color: Colors.white70)),
              const SizedBox(height: 20),

              // Contact buttons row
              Row(children: [
                // Call button
                Expanded(
                  child: _ContactBtn(
                    icon: Icons.phone_rounded,
                    label: 'Appeler',
                    onTap: () => _call(context),
                    bg: Colors.white,
                    fg: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                // WhatsApp button
                Expanded(
                  child: _ContactBtn(
                    icon: Icons.chat_rounded,
                    label: 'WhatsApp',
                    onTap: () => _whatsapp(context),
                    bg: Colors.white.withValues(alpha: 0.15),
                    fg: Colors.white,
                    outlined: true,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              // Email full-width
              SizedBox(
                width: double.infinity,
                child: _ContactBtn(
                  icon: Icons.email_rounded,
                  label: _supportEmail,
                  onTap: () => _email(context),
                  bg: Colors.white.withValues(alpha: 0.1),
                  fg: Colors.white,
                  outlined: true,
                ),
              ),
            ]),
          ),

          const SizedBox(height: 28),

          // ── Contact info card ─────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: const Column(children: [
              _ContactInfoRow(Icons.phone_outlined, 'Téléphone', _supportDisplay, AppColors.primary),
              Divider(height: 20, thickness: 0.5),
              _ContactInfoRow(Icons.email_outlined, 'Email', _supportEmail, AppColors.info),
              Divider(height: 20, thickness: 0.5),
              _ContactInfoRow(Icons.schedule_rounded, 'Horaires', 'Lun–Dim · 08h–22h', AppColors.warning),
            ]),
          ),

          const SizedBox(height: 28),

          // ── FAQ ───────────────────────────────────────────────
          Text('Questions fréquentes',
            style: GoogleFonts.outfit(
              fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
          const SizedBox(height: 14),

          const _FaqItem(
            q: 'Comment accepter une mission ?',
            a: 'Depuis l\'onglet Carte, une fiche de mission apparaît automatiquement. '
               'Appuyez sur «Accepter» dans les 30 secondes pour confirmer.',
          ),
          const _FaqItem(
            q: 'Que faire si le client ne répond pas ?',
            a: 'Patientez 5 minutes à l\'adresse indiquée. Si pas de réponse, '
               'contactez le support via le bouton «Appeler» ci-dessus.',
          ),
          const _FaqItem(
            q: 'Comment contester un paiement ?',
            a: 'Envoyez un email à $_supportEmail avec votre ID de mission '
               'et le montant concerné. Notre équipe répond sous 24h.',
          ),
          const _FaqItem(
            q: 'Comment signaler un problème technique ?',
            a: 'Appelez le support ou envoyez un email avec une capture d\'écran '
               'de l\'erreur. Précisez votre numéro de téléphone enregistré.',
          ),
          const _FaqItem(
            q: 'Comment recevoir mon paiement ?',
            a: 'Consultez votre solde dans l\'onglet Wallet et contactez votre '
               'responsable GO212 pour recevoir votre paiement en espèces ou par virement.',
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }

  void _snack(BuildContext ctx, String msg) =>
    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.inter(color: Colors.white)),
      backgroundColor: AppColors.primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
}

// ── Contact button ────────────────────────────────────────────────
class _ContactBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color bg, fg;
  final bool outlined;
  const _ContactBtn({
    required this.icon, required this.label,
    required this.onTap, required this.bg, required this.fg,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: outlined ? Border.all(color: Colors.white.withValues(alpha: 0.3)) : null,
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 7),
        Flexible(child: Text(label,
          style: GoogleFonts.outfit(
            fontSize: 13, fontWeight: FontWeight.w700, color: fg),
          overflow: TextOverflow.ellipsis)),
      ]),
    ),
  );
}

// ── Info row ─────────────────────────────────────────────────────
class _ContactInfoRow extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _ContactInfoRow(this.icon, this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Row(children: [
    Container(
      width: 38, height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, size: 18, color: color),
    ),
    const SizedBox(width: 12),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
          style: GoogleFonts.inter(
            fontSize: 10, color: AppColors.textHint, fontWeight: FontWeight.w500)),
        Text(value,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w600)),
      ]),
    ),
  ]);
}

// ── FAQ accordion ─────────────────────────────────────────────────
class _FaqItem extends StatefulWidget {
  final String q, a;
  const _FaqItem({required this.q, required this.a});
  @override
  State<_FaqItem> createState() => _FaqItemState();
}

class _FaqItemState extends State<_FaqItem> with SingleTickerProviderStateMixin {
  bool _open = false;
  late AnimationController _ctrl;
  late Animation<double> _rot;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 200));
    _rot = Tween(begin: 0.0, end: 0.5).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _ctrl.forward() : _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: GestureDetector(
      onTap: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _open
                ? AppColors.primary.withValues(alpha: 0.3)
                : Colors.transparent),
          boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.help_outline_rounded,
                size: 16, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.q,
              style: GoogleFonts.outfit(
                fontSize: 14, fontWeight: FontWeight.w600,
                color: AppColors.text))),
            RotationTransition(
              turns: _rot,
              child: const Icon(Icons.expand_more_rounded,
                color: AppColors.textHint),
            ),
          ]),
          if (_open) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, thickness: 0.5),
            const SizedBox(height: 12),
            Text(widget.a,
              style: GoogleFonts.inter(
                fontSize: 13, color: AppColors.textSecondary, height: 1.55)),
          ],
        ]),
      ),
    ),
  );
}
