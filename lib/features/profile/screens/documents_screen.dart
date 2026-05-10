import 'package:flutter/material.dart';
import 'package:driver_app/core/theme/app_theme.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});
  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final List<_Doc> _docs = [
    _Doc('Carte Nationale d\'Identité', 'CIN', Icons.badge_rounded, 'Validé', true, '12/2030'),
    _Doc('Permis de conduire', 'Catégorie A', Icons.card_membership_rounded, 'Validé', true, '06/2028'),
    _Doc('Assurance véhicule', 'Tous risques', Icons.security_rounded, 'Validé', true, '03/2026'),
    _Doc('Carte grise', 'Moto', Icons.description_rounded, 'En attente', false, '-'),
    _Doc('Certificat de visite technique', 'Annuel', Icons.verified_rounded, 'Non soumis', false, '-'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
        title: const Text('Documents', style: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        // Summary
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF00C16A), Color(0xFF009B52)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.folder_rounded, color: Colors.white, size: 24)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Vos documents', style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
              Text('${_docs.where((d) => d.isValid).length}/${_docs.length} validés',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: Colors.white.withOpacity(0.8))),
            ])),
          ]),
        ),
        const SizedBox(height: 20),
        ..._docs.map((d) => _DocCard(doc: d, onUpload: () {
          setState(() { d.status = 'En attente'; });
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('📄 ${d.title} soumis pour vérification'),
            backgroundColor: AppTheme.statusPending, behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ));
        })),
      ]),
    );
  }
}

class _Doc {
  final String title, subtitle; final IconData icon; String status; bool isValid; final String expiry;
  _Doc(this.title, this.subtitle, this.icon, this.status, this.isValid, this.expiry);
}

class _DocCard extends StatelessWidget {
  final _Doc doc; final VoidCallback onUpload;
  const _DocCard({required this.doc, required this.onUpload});
  @override
  Widget build(BuildContext context) {
    final statusColor = doc.status == 'Validé' ? AppTheme.statusCompleted
        : doc.status == 'En attente' ? AppTheme.statusPending : AppTheme.textHint;
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: AppTheme.cardShadow),
      child: Column(children: [
        Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(doc.icon, color: statusColor, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doc.title, style: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(height: 3),
            Text(doc.subtitle, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.textSecondary)),
          ])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
            child: Text(doc.status, style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w600, color: statusColor)),
          ),
        ]),
        if (doc.isValid) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.calendar_today_rounded, size: 13, color: AppTheme.textHint),
            const SizedBox(width: 6),
            Text('Expire: ${doc.expiry}', style: const TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.textHint)),
          ]),
        ],
        if (!doc.isValid) ...[
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, height: 40, child: OutlinedButton.icon(
            onPressed: onUpload,
            icon: const Icon(Icons.upload_rounded, size: 16),
            label: const Text('Soumettre'),
            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.primaryGreen,
              side: const BorderSide(color: AppTheme.primaryGreen),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          )),
        ],
      ]),
    ));
  }
}
