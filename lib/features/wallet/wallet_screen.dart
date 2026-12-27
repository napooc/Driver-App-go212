import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/wallet_models.dart';
import 'package:driver_app/core/state/wallet_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key, this.controller, this.autoLoad = true});

  final WalletController? controller;
  final bool autoLoad;

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  late final WalletController _ctrl;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ctrl = widget.controller ?? WalletController();
    _ctrl.addListener(_onChanged);
    if (widget.autoLoad) {
      _ctrl.load();
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onChanged);
    if (_ownsController) _ctrl.dispose();
    super.dispose();
  }

  void _showPayoutRequest() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PayoutSheet(balance: _ctrl.summary.balanceDh),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _ctrl.summary;
    final txs = s.transactions;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => _ctrl.load(silent: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: _WalletHeader(
                balance: s.balanceDh,
                totalEarned: s.totalEarnedDh,
                totalPaid: s.totalPaidDh,
                showBalance: _ctrl.showBalance,
                loading: _ctrl.loading,
                refreshing: _ctrl.refreshing,
                onToggleBalance: _ctrl.toggleShowBalance,
                onRefresh: () => _ctrl.load(silent: true),
                onPayout: _showPayoutRequest,
              ),
            ),
            if (_ctrl.loading)
              SliverPadding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, _) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.divider.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    childCount: 5,
                  ),
                ),
              )
            else if (_ctrl.error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _WalletError(
                  message: _ctrl.error!,
                  onRetry: _ctrl.load,
                ),
              )
            else if (txs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyWallet(),
              )
            else
              SliverPadding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      if (i == 0) return _TxHeader(count: txs.length);
                      return _TxCard(
                        tx: txs[i - 1],
                        showBalance: _ctrl.showBalance,
                      );
                    },
                    childCount: txs.length + 1,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WalletHeader extends StatelessWidget {
  const _WalletHeader({
    required this.balance,
    required this.totalEarned,
    required this.totalPaid,
    required this.showBalance,
    required this.loading,
    required this.refreshing,
    required this.onToggleBalance,
    required this.onRefresh,
    required this.onPayout,
  });

  final double balance, totalEarned, totalPaid;
  final bool showBalance, loading, refreshing;
  final VoidCallback onToggleBalance, onRefresh, onPayout;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.gradientPrimaryDeep,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (canPop) ...[
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white, size: 20),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  'Mon Portefeuille GoEat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: onRefresh,
                icon: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: refreshing
                      ? const Padding(
                          padding: EdgeInsets.all(9),
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded,
                          color: Colors.white, size: 18),
                ),
              ),
              IconButton(
                tooltip: showBalance ? 'Masquer le solde' : 'Afficher le solde',
                onPressed: onToggleBalance,
                icon: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    showBalance
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.account_balance_wallet_rounded,
                        color: AppColors.primary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'SOLDE À RECEVOIR',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'GoEat',
                        style: GoogleFonts.outfit(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  loading
                      ? Container(
                          height: 44,
                          width: 180,
                          decoration: BoxDecoration(
                            color: AppColors.divider,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        )
                      : Text(
                          showBalance
                              ? '${balance.toStringAsFixed(2)} DH'
                              : '•••••• DH',
                          style: GoogleFonts.outfit(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primary,
                          ),
                        ),
                  const SizedBox(height: 4),
                  Text(
                    'Frais de livraison accumulés',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    _BalanceStat(
                      '${DriverStore.instance.totalCompleted}',
                      'Session',
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      color: AppColors.divider,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    Expanded(
                      child: _BalanceStat(
                        showBalance
                            ? '${totalEarned.toStringAsFixed(0)} DH'
                            : '•••',
                        'Total gagné',
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      color: AppColors.divider,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    Expanded(
                      child: _BalanceStat(
                        showBalance
                            ? '${totalPaid.toStringAsFixed(0)} DH'
                            : '•••',
                        'Reçu',
                      ),
                    ),
                  ]),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: _HeaderBtn(
                icon: Icons.send_rounded,
                label: 'Demander paiement',
                primary: true,
                onTap: onPayout,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _BalanceStat extends StatelessWidget {
  const _BalanceStat(this.value, this.label);
  final String value, label;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
}

class _HeaderBtn extends StatelessWidget {
  const _HeaderBtn({
    required this.icon,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: primary ? Colors.white : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: primary
                ? null
                : Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(
              icon,
              size: 16,
              color: primary ? AppColors.primaryDeep : Colors.white,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: primary ? AppColors.primaryDeep : Colors.white,
              ),
            ),
          ]),
        ),
      );
}

class _TxHeader extends StatelessWidget {
  const _TxHeader({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Row(children: [
          Text(
            'Transactions',
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
          const Spacer(),
          Text(
            '$count opérations',
            style: GoogleFonts.inter(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ]),
      );
}

class _TxCard extends StatelessWidget {
  const _TxCard({required this.tx, required this.showBalance});
  final WalletTransaction tx;
  final bool showBalance;

  @override
  Widget build(BuildContext context) {
    final isCredit = tx.kind == WalletTxKind.credit;
    final isPayout = tx.kind == WalletTxKind.payout;
    final timeStr = tx.createdAt != null
        ? DateFormat('dd/MM · HH:mm', 'fr').format(tx.createdAt!.toLocal())
        : '—';

    final Color iconColor = isCredit
        ? AppColors.success
        : isPayout
            ? const Color(0xFF7C3AED)
            : AppColors.danger;
    final Color iconBg = isCredit
        ? const Color(0xFFDCFCE7)
        : isPayout
            ? const Color(0xFFF3E8FF)
            : const Color(0xFFFEE2E2);
    final IconData icon = isCredit
        ? Icons.add_circle_rounded
        : isPayout
            ? Icons.payments_rounded
            : Icons.remove_circle_rounded;
    final amountText = !showBalance
        ? '•••• DH'
        : '${isCredit ? '+' : ''}${tx.amountDh.toStringAsFixed(2)} DH';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.text.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tx.description,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (tx.restaurantName != null)
                Text(
                  '🍽️ ${tx.restaurantName}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (tx.deliveryAddress != null && tx.restaurantName == null)
                Text(
                  '📍 ${tx.deliveryAddress}',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              Text(
                timeStr,
                style:
                    GoogleFonts.inter(fontSize: 10, color: AppColors.textHint),
              ),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            amountText,
            style: GoogleFonts.outfit(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: iconColor,
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isCredit
                  ? 'Crédit'
                  : isPayout
                      ? 'Paiement'
                      : 'Débit',
              style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: iconColor,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _WalletError extends StatelessWidget {
  const _WalletError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.wifi_off_rounded,
                size: 40, color: AppColors.danger),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('Réessayer'),
            ),
          ]),
        ),
      );
}

class _EmptyWallet extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: AppColors.gradientPrimary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: const Icon(Icons.account_balance_wallet_rounded,
                  color: Colors.white, size: 36),
            ),
            const SizedBox(height: 20),
            Text(
              'Aucune transaction',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Vos frais de livraison GoEat apparaîtront\nici après vérification par l\'admin.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ]),
        ),
      );
}

class _PayoutSheet extends StatelessWidget {
  const _PayoutSheet({required this.balance});
  final double balance;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surfaceWarm,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Paiement du solde',
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            Text(
              'Aucune demande automatique n\'est encore disponible.',
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColors.gradientPrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(children: [
                const Icon(Icons.account_balance_wallet_rounded,
                    color: Colors.white, size: 28),
                const SizedBox(width: 14),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Solde disponible',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                  Text(
                    '${balance.toStringAsFixed(2)} DH',
                    style: GoogleFonts.outfit(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline_rounded,
                    color: AppColors.primary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Contactez votre responsable GO212 pour recevoir votre paiement en espèces ou par virement.',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AppColors.primary,
                      height: 1.5,
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Compris',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
