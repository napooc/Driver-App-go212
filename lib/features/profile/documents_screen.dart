import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final _docs = [
    _Doc('Carte Nationale d\'Identité', 'CIN', Icons.badge_rounded, 'Validé', true, '12/2030'),
    _Doc('Permis de conduire', 'Catégorie A', Icons.card_membership_rounded, 'Validé', true,
        '06/2028'),
    _Doc('Assurance véhicule', 'Tous risques', Icons.security_rounded, 'Validé', true, '03/2026'),
    _Doc('Carte grise', 'Moto', Icons.description_rounded, 'En attente', false, '-'),
    _Doc('Certificat visite technique', 'Annuel', Icons.verified_rounded, 'Non soumis', false, '-'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
          title: Text('Documents',
              style: GoogleFonts.inter(fontSize: 17, fontWeight: FontWeight.w700))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
            padding: const EdgeInsets.all(16),
            decoration:
                BoxDecoration(color: AppColors.softGreen, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                      color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.folder_rounded, color: AppColors.primaryDark, size: 24)),
              const SizedBox(width: 14),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Vos documents',
                    style: GoogleFonts.inter(
                        fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                Text('${_docs.where((d) => d.valid).length}/${_docs.length} validés',
                    style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
              ])),
            ])),
        const SizedBox(height: 16),
        ..._docs.map((d) {
          final color = d.status == 'Validé'
              ? AppColors.success
              : d.status == 'En attente'
                  ? AppColors.warning
                  : AppColors.textHint;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4))
                ]),
            child: Column(children: [
              Row(children: [
                Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(d.icon, color: color, size: 22)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.title,
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(d.subtitle,
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                ])),
                Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(d.status,
                        style: GoogleFonts.inter(
                            fontSize: 11, fontWeight: FontWeight.w600, color: color))),
              ]),
              if (d.valid) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.calendar_today_rounded, size: 13, color: AppColors.textHint),
                  const SizedBox(width: 6),
                  Text('Expire: ${d.expiry}',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textHint))
                ])
              ],
              if (!d.valid) ...[
                const SizedBox(height: 12),
                SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        setState(() => d.status = 'En attente');
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('📄 ${d.title} soumis'),
                            backgroundColor: AppColors.warning,
                            behavior: SnackBarBehavior.floating,
                            shape:
                                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))));
                      },
                      icon: const Icon(Icons.upload_rounded, size: 16),
                      label: const Text('Soumettre'),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    ))
              ],
            ]),
          );
        }),
      ]),
    );
  }
}

class _Doc {
  final String title, subtitle;
  final IconData icon;
  String status;
  final bool valid;
  final String expiry;
  _Doc(this.title, this.subtitle, this.icon, this.status, this.valid, this.expiry);
}
