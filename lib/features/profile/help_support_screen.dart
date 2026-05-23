import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
        title: Text('Aide & Support', style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.all(24), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF00C853), Color(0xFF007A3D)]), borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            const Icon(Icons.support_agent_rounded, size: 48, color: Colors.white),
            const SizedBox(height: 12),
            Text('Besoin d\'aide ?', style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
            Text('Notre équipe est disponible 24/7', style: GoogleFonts.inter(fontSize: 14, color: Colors.white70)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: ElevatedButton.icon(
                onPressed: () => _snack(context, '📞 Appel vers le support...'),
                icon: const Icon(Icons.phone_rounded, size: 18), label: const Text('Appeler'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 12)),
              )),
              const SizedBox(width: 12),
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _snack(context, '✉️ Email à support@go212.ma'),
                icon: const Icon(Icons.email_rounded, size: 18), label: const Text('Email'),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 12)),
              )),
            ]),
          ]),
        ),
        const SizedBox(height: 24),
        Text('Questions fréquentes', style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        _FaqItem(q: 'Comment accepter une mission ?', a: 'Rendez-vous sur l\'accueil, cliquez sur une mission à venir, puis appuyez sur "Accepter la mission".'),
        _FaqItem(q: 'Comment contacter un client ?', a: 'Depuis le suivi en direct ou le détail de la mission, utilisez les boutons "Appeler" ou "Message".'),
        _FaqItem(q: 'Comment recharger mon solde ?', a: 'Allez dans l\'onglet Portefeuille et cliquez sur "Recharger". Entrez le montant souhaité.'),
        _FaqItem(q: 'Comment mettre à jour mes documents ?', a: 'Allez dans Profil > Documents, puis cliquez sur "Soumettre" pour les documents manquants.'),
        _FaqItem(q: 'Comment signaler un problème ?', a: 'Contactez-nous via le bouton "Appeler" ci-dessus ou envoyez un email à support@go212.ma.'),
      ]),
    );
  }

  void _snack(BuildContext ctx, String msg) => ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg), backgroundColor: AppColors.primary, behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
}

class _FaqItem extends StatefulWidget {
  final String q, a;
  const _FaqItem({required this.q, required this.a});
  @override
  State<_FaqItem> createState() => _FaqItemState();
}

class _FaqItemState extends State<_FaqItem> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 10), child: GestureDetector(onTap: () => setState(() => _open = !_open),
    child: AnimatedContainer(duration: const Duration(milliseconds: 250), padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 32, height: 32, decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.08), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.help_outline_rounded, size: 16, color: AppColors.primary)),
          const SizedBox(width: 12),
          Expanded(child: Text(widget.q, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600))),
          Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppColors.textHint),
        ]),
        if (_open) ...[const SizedBox(height: 12), const Divider(height: 1), const SizedBox(height: 12), Text(widget.a, style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5))],
      ]))));
}
