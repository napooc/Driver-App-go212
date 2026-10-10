import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:intl/intl.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> with SingleTickerProviderStateMixin {
  bool _showBalance = true;
  bool _loading = true;
  bool _refreshing = false;

  double _balance = 0;
  double _totalEarned = 0;
  double _totalPaid = 0;
  List<Map<String, dynamic>> _txs = [];

  late AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
      ..repeat();
    _loadWallet();
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWallet({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    else setState(() => _refreshing = true);
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) { setState(() { _loading = false; _refreshing = false; }); return; }

      final res = await http.get(
        Uri.parse('${AppConfig.baseUrl}/api/goeat/driver/wallet'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _balance      = (data['balance_dh'] as num? ?? 0).toDouble();
            _totalEarned  = (data['total_earned'] as num? ?? 0).toDouble();
            _totalPaid    = (data['total_paid']   as num? ?? 0).toDouble();
            _txs          = List<Map<String, dynamic>>.from(data['transactions'] ?? []);
          });
        }
      }
    } catch (e) {
      debugPrint('Wallet load error: $e');
    } finally {
      if (mounted) setState(() { _loading = false; _refreshing = false; });
    }
  }

  void _showPayoutRequest() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PayoutSheet(balance: _balance),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _loadWallet(silent: true),
        child: Column(children: [
          // ── Premium header ──────────────────────────────────────────────
          _WalletHeader(
            balance: _balance,
            totalEarned: _totalEarned,
            totalPaid: _totalPaid,
            showBalance: _showBalance,
            loading: _loading,
            refreshing: _refreshing,
            onToggleBalance: () => setState(() => _showBalance = !_showBalance),
            onRefresh: () => _loadWallet(silent: true),
            onPayout: _showPayoutRequest,
          ),

          // ── Transactions list ───────────────────────────────────────────
          Expanded(
            child: _loading
              ? _ShimmerList()
              : _txs.isEmpty
                ? _EmptyWallet()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    itemCount: _txs.length + 1,
                    itemBuilder: (_, i) {
                      if (i == 0) return _TxHeader(count: _txs.length);
                      final tx = _txs[i - 1];
                      return _TxCard(tx: tx);
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ── Wallet Header ─────────────────────────────────────────────────────────────
class _WalletHeader extends StatelessWidget {
  final double balance, totalEarned, totalPaid;
  final bool showBalance, loading, refreshing;
  final VoidCallback onToggleBalance, onRefresh, onPayout;

  const _WalletHeader({
    required this.balance, required this.totalEarned, required this.totalPaid,
    required this.showBalance, required this.loading, required this.refreshing,
    required this.onToggleBalance, required this.onRefresh, required this.onPayout,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: AppColors.gradientPrimaryDeep,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Top row: title + icons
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
            Text('Mon Portefeuille GoEat', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
            const Spacer(),
            GestureDetector(
              onTap: onRefresh,
              child: Container(width: 38, height: 38,
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                child: refreshing
                  ? const Padding(padding: EdgeInsets.all(9), child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, color: Colors.white, size: 18)),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onToggleBalance,
              child: Container(width: 38, height: 38,
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                child: Icon(showBalance ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: Colors.white, size: 18)),
            ),
          ]),
          const SizedBox(height: 24),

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
                const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary, size: 18),
                const SizedBox(width: 8),
                Text('SOLDE À RECEVOIR', style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: AppColors.textSecondary)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(8)),
                  child: Text('GoEat', style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ),
              ]),
              const SizedBox(height: 12),
              loading
                ? Container(height: 44, width: 180, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(8)))
                : Text(
                    showBalance ? '${balance.toStringAsFixed(2)} DH' : '•••••• DH',
                    style: GoogleFonts.outfit(fontSize: 38, fontWeight: FontWeight.w900, color: AppColors.primary),
                  ),
              const SizedBox(height: 4),
              Text('Frais de livraison accumulés', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
              const SizedBox(height: 16),

              // Stats row
              Row(children: [
                _BalanceStat('${DriverStore.instance.totalCompleted}', 'Livraisons'),
                Container(width: 1, height: 28, color: AppColors.divider, margin: const EdgeInsets.symmetric(horizontal: 14)),
                _BalanceStat(showBalance ? '${totalEarned.toStringAsFixed(0)} DH' : '•••', 'Total gagné'),
                Container(width: 1, height: 28, color: AppColors.divider, margin: const EdgeInsets.symmetric(horizontal: 14)),
                _BalanceStat(showBalance ? '${totalPaid.toStringAsFixed(0)} DH' : '•••', 'Reçu'),
              ]),
            ]),
          ),
          const SizedBox(height: 18),

          // Action buttons
          Row(children: [
            Expanded(child: _HeaderBtn(
              icon: Icons.send_rounded,
              label: 'Demander paiement',
              primary: true,
              onTap: onPayout,
            )),
            const SizedBox(width: 12),
            Expanded(child: _HeaderBtn(
              icon: Icons.history_rounded,
              label: 'Historique',
              primary: false,
              onTap: () {}, // already showing below
            )),
          ]),
        ]),
      ),
    ),
  );
}

class _BalanceStat extends StatelessWidget {
  final String value, label;
  const _BalanceStat(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(value, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
    Text(label, style: GoogleFonts.inter(fontSize: 10, color: AppColors.textSecondary)),
  ]);
}

class _HeaderBtn extends StatelessWidget {
  final IconData icon; final String label; final bool primary; final VoidCallback onTap;
  const _HeaderBtn({required this.icon, required this.label, required this.primary, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: primary ? Colors.white : Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: primary ? null : Border.all(color: Colors.white.withOpacity(0.25)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 16, color: primary ? AppColors.primaryDeep : Colors.white),
        const SizedBox(width: 7),
        Text(label, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700,
            color: primary ? AppColors.primaryDeep : Colors.white)),
      ]),
    ),
  );
}

// ── Transaction card ──────────────────────────────────────────────────────────
class _TxHeader extends StatelessWidget {
  final int count;
  const _TxHeader({required this.count});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Row(children: [
      Text('Transactions', style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
      const Spacer(),
      Text('$count opérations', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
    ]),
  );
}

class _TxCard extends StatelessWidget {
  final Map<String, dynamic> tx;
  const _TxCard({required this.tx});

  @override
  Widget build(BuildContext context) {
    final isCredit = tx['tx_type'] == 'credit';
    final isPayout = tx['tx_type'] == 'payout';
    final amount = double.tryParse(tx['amount_dh']?.toString() ?? '0') ?? 0.0;
    final desc = tx['description']?.toString() ?? 'Transaction';
    final rest = tx['restaurant_name']?.toString();
    final addr = tx['delivery_address']?.toString();
    DateTime? dt;
    try { dt = DateTime.parse(tx['created_at']?.toString() ?? ''); } catch (_) {}
    final timeStr = dt != null ? DateFormat('dd/MM · HH:mm', 'fr').format(dt.toLocal()) : '—';

    final Color iconColor = isCredit ? AppColors.success : isPayout ? const Color(0xFF7C3AED) : AppColors.danger;
    final Color iconBg    = isCredit ? const Color(0xFFDCFCE7) : isPayout ? const Color(0xFFF3E8FF) : const Color(0xFFFEE2E2);
    final IconData icon   = isCredit ? Icons.add_circle_rounded : isPayout ? Icons.payments_rounded : Icons.remove_circle_rounded;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        Container(
          width: 46, height: 46,
          decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(desc, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (rest != null) Text('🍽️ $rest', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (addr != null && rest == null) Text('📍 $addr', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(timeStr, style: GoogleFonts.inter(fontSize: 10, color: AppColors.textHint)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            '${isCredit ? '+' : isPayout ? '' : ''}${amount.toStringAsFixed(2)} DH',
            style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w900,
              color: isCredit ? AppColors.success : isPayout ? const Color(0xFF7C3AED) : AppColors.danger),
          ),
          Container(
            margin: const EdgeInsets.only(top: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(6)),
            child: Text(
              isCredit ? 'Crédit' : isPayout ? 'Paiement' : 'Débit',
              style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w800, color: iconColor, letterSpacing: 0.3),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────
class _EmptyWallet extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 80, height: 80,
          decoration: BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.2), blurRadius: 20)]),
          child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 36),
        ),
        const SizedBox(height: 20),
        Text('Aucune transaction', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
        const SizedBox(height: 8),
        Text('Vos frais de livraison GoEat apparaîtront\nici après vérification par l\'admin.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
      ]),
    ),
  );
}

// ── Shimmer loading list ──────────────────────────────────────────────────────
class _ShimmerList extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    itemCount: 5,
    itemBuilder: (_, i) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      height: 72,
      decoration: BoxDecoration(
        color: AppColors.divider.withOpacity(0.5),
        borderRadius: BorderRadius.circular(18),
      ),
    ),
  );
}

// ── Payout request sheet ──────────────────────────────────────────────────────
class _PayoutSheet extends StatelessWidget {
  final double balance;
  const _PayoutSheet({required this.balance});
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
    decoration: const BoxDecoration(
      color: AppColors.surfaceWarm,
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(child: Container(width: 40, height: 4,
        decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),
      const SizedBox(height: 20),
      Text('Demande de paiement', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
      Text('Votre solde sera payé par l\'équipe GO212', style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary)),
      const SizedBox(height: 24),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: AppColors.gradientPrimary, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 28),
          const SizedBox(width: 14),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Solde disponible', style: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.7))),
            Text('${balance.toStringAsFixed(2)} DH',
              style: GoogleFonts.outfit(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white)),
          ]),
        ]),
      ),
      const SizedBox(height: 20),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primary.withOpacity(0.2))),
        child: Row(children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.primary, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(
            'Contactez votre responsable GO212 pour recevoir votre paiement en espèces ou virement.',
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.primary, height: 1.5),
          )),
        ]),
      ),
      const SizedBox(height: 20),
      SizedBox(width: double.infinity, height: 54, child: ElevatedButton(
        onPressed: () {
          HapticFeedback.mediumImpact();
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('✅ Demande envoyée à l\'admin GO212'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ));
        },
        child: Text('Confirmer la demande', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
      )),
    ]),
  );
}
