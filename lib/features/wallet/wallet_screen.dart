import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:intl/intl.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  bool _showBalance = true;
  double _balance = 0;
  final List<Transaction> _txs = [];

  void _showRecharge() {
    final ctrl = TextEditingController();
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        decoration: const BoxDecoration(color: AppColors.surfaceWarm, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text('Recharger mon compte', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text)),
          Text('Ajouter des fonds à votre portefeuille', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: AppColors.gradientPrimary, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Montant (MAD)', style: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.7))),
              TextField(
                controller: ctrl, keyboardType: TextInputType.number,
                style: GoogleFonts.outfit(fontSize: 36, fontWeight: FontWeight.w800, color: Colors.white),
                decoration: InputDecoration(
                  border: InputBorder.none, hintText: '0', fillColor: Colors.transparent, filled: true,
                  hintStyle: GoogleFonts.outfit(fontSize: 36, fontWeight: FontWeight.w800, color: Colors.white.withOpacity(0.4)),
                  suffixText: 'MAD', suffixStyle: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white.withOpacity(0.7)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Row(children: [50, 100, 200, 500].map((a) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(onTap: () { ctrl.text = a.toString(); },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.divider)),
                child: Center(child: Text('$a', style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primary))),
              ))))).toList()),
          const SizedBox(height: 24),
          SizedBox(width: double.infinity, height: 54, child: ElevatedButton(
            onPressed: () {
              final amt = double.tryParse(ctrl.text) ?? 0;
                if (amt > 0) {
                  setState(() {
                    _balance += amt;
                    _txs.insert(0, Transaction(title: 'Recharge compte', amount: amt, isCredit: true, date: DateTime.now(), icon: Icons.add_circle_rounded));
                  });
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('✅ Recharge de ${amt.toStringAsFixed(0)} MAD ajoutée !'),
                  backgroundColor: AppColors.success, behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))));
                }
            },
            child: Text('Confirmer la recharge', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          )),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txs = _txs;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(children: [
        // ── Premium Wallet Card header ──
        Container(
          decoration: const BoxDecoration(
            gradient: AppColors.gradientPrimaryDeep,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Mon Portefeuille', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => setState(() => _showBalance = !_showBalance),
                    child: Container(width: 38, height: 38,
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                      child: Icon(_showBalance ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: Colors.white, size: 18)),
                  ),
                ]),
                const SizedBox(height: 28),
                // Balance card
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.15), blurRadius: 20, offset: const Offset(0, 8))],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary, size: 20),
                      const SizedBox(width: 8),
                      Text('SOLDE DISPONIBLE', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: AppColors.textSecondary)),
                    ]),
                    const SizedBox(height: 14),
                    Text(
                      _showBalance ? '${_balance.toStringAsFixed(2)} MAD' : '•••••• MAD',
                      style: GoogleFonts.outfit(fontSize: 36, fontWeight: FontWeight.w900, color: AppColors.primary),
                    ),
                    const SizedBox(height: 16),
                    Row(children: [
                      _WalletMiniStat('${DriverStore.instance.totalCompleted}', 'Courses'),
                      Container(width: 1, height: 28, color: AppColors.divider, margin: const EdgeInsets.symmetric(horizontal: 16)),
                      _WalletMiniStat('${DriverStore.instance.driverRating}', 'Note'),
                      Container(width: 1, height: 28, color: AppColors.divider, margin: const EdgeInsets.symmetric(horizontal: 16)),
                      _WalletMiniStat('Actif', 'Statut'),
                    ]),
                  ]),
                ),
                const SizedBox(height: 18),
                // Action buttons
                Row(children: [
                  Expanded(child: _WalletBtn(Icons.add_rounded, 'Recharger', true, _showRecharge)),
                  const SizedBox(width: 12),
                  Expanded(child: _WalletBtn(Icons.send_rounded, 'Retrait', false, () => ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: const Text('Retrait via l\'admin GO212'), backgroundColor: AppColors.primary, behavior: SnackBarBehavior.floating)))),
                ]),
              ]),
            ),
          ),
        ),

        // ── Transactions ──
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Row(children: [
            Text('Transactions', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
            const Spacer(),
            Text('${txs.length} opérations', style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
        Expanded(child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: txs.length,
          itemBuilder: (_, i) {
            final tx = txs[i];
            final diff = DateTime.now().difference(tx.date);
            final ago = diff.inMinutes < 60 ? '${diff.inMinutes} min' : diff.inHours < 24 ? '${diff.inHours}h' : '${diff.inDays}j';
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 4))],
              ),
              child: Row(children: [
                Container(width: 44, height: 44,
                  decoration: BoxDecoration(
                    gradient: tx.isCredit ? AppColors.gradientPrimary : const LinearGradient(colors: [Color(0xFFFF6B6B), AppColors.danger]),
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [BoxShadow(color: (tx.isCredit ? AppColors.primary : AppColors.danger).withOpacity(0.2), blurRadius: 8)],
                  ),
                  child: Icon(tx.icon, color: Colors.white, size: 20)),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tx.title, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('Il y a $ago', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
                ])),
                Text('${tx.isCredit ? '+' : ''}${tx.amount.toStringAsFixed(0)} MAD',
                  style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: tx.isCredit ? AppColors.primary : AppColors.danger)),
              ]),
            );
          },
        )),
      ]),
    );
  }
}

class _WalletMiniStat extends StatelessWidget {
  final String value, label;
  const _WalletMiniStat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(value, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
    Text(label, style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondary)),
  ]);
}

class _WalletBtn extends StatelessWidget {
  final IconData icon; final String label; final bool primary; final VoidCallback onTap;
  const _WalletBtn(this.icon, this.label, this.primary, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: primary ? Colors.white : Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: primary ? null : Border.all(color: Colors.white.withOpacity(0.2)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 18, color: primary ? AppColors.primaryDeep : Colors.white),
        const SizedBox(width: 8),
        Text(label, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: primary ? AppColors.primaryDeep : Colors.white)),
      ]),
    ),
  );
}
