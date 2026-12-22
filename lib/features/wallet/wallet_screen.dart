import 'package:driver_app/core/widgets/driver_ui.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;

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

  bool _failed = false;

  @override
  void initState() {
    super.initState();

    _loadWallet();
  }

  Future<void> _loadWallet({bool silent = false}) async {
    if (!silent) {
      setState(() => _loading = true);
    } else {
      setState(() => _refreshing = true);
    }
    try {
      const storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) {
        _failed = true;
        return;
      }

      final res = await http.get(
        Uri.parse('${AppConfig.baseUrl}/api/goeat/driver/wallet'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as Map<String, dynamic>;
        if (mounted) {
          setState(() {
            _failed = false;
            _balance = (data['balance_dh'] as num? ?? 0).toDouble();
            _totalEarned = (data['total_earned'] as num? ?? 0).toDouble();
            _totalPaid = (data['total_paid'] as num? ?? 0).toDouble();
            _txs = List<Map<String, dynamic>>.from(data['transactions'] ?? []);
          });
        }
      } else {
        _failed = true;
      }
    } catch (e) {
      _failed = true;
      debugPrint('Wallet load error: $e');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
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
    String amount(double value) => _showBalance ? dh(value) : '•••• DH';
    return Scaffold(
        body: RefreshIndicator(
            onRefresh: () => _loadWallet(silent: true),
            child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: 1 + (_loading || _failed ? 0 : _txs.length),
                itemBuilder: (context, index) {
                  if (index > 0) return _TxCard(tx: _txs[index - 1], visible: _showBalance);
                  return Column(children: [
                    PageTitle('Portefeuille', actions: [
                      IconButton(
                          tooltip: 'Actualiser',
                          onPressed:
                              _refreshing || _loading ? null : () => _loadWallet(silent: true),
                          icon: const Icon(Icons.refresh))
                    ]),
                    if (_refreshing) const LinearProgressIndicator(minHeight: 2),
                    if (_loading)
                      const Notice('Chargement du solde…', busy: true)
                    else if (_failed)
                      Notice('Portefeuille indisponible', icon: Icons.cloud_off, retry: _loadWallet)
                    else ...[
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Panel(
                              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              const Expanded(child: Text('Solde disponible')),
                              IconButton(
                                  tooltip:
                                      _showBalance ? 'Masquer les montants' : 'Voir les montants',
                                  onPressed: () => setState(() => _showBalance = !_showBalance),
                                  icon: Icon(_showBalance
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined))
                            ]),
                            Text(amount(_balance),
                                style: Theme.of(context)
                                    .textTheme
                                    .displayMedium
                                    ?.copyWith(color: AppColors.primaryDark)),
                            const Divider(height: 32),
                            Row(children: [
                              Metric('Total gagné', amount(_totalEarned)),
                              Metric('Total reçu', amount(_totalPaid))
                            ]),
                            const SizedBox(height: 18),
                            PrimaryButton(
                                label: 'Demander un paiement',
                                icon: Icons.north_east,
                                onPressed: _showPayoutRequest)
                          ]))),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(18, 24, 18, 12),
                          child: Row(children: [
                            Expanded(
                                child: Text('Transactions',
                                    style: Theme.of(context).textTheme.titleLarge)),
                            Pill('${_txs.length}')
                          ])),
                      if (_txs.isEmpty)
                        const Notice('Aucune transaction', icon: Icons.receipt_long_outlined)
                    ]
                  ]);
                })));
  }
}

class _TxCard extends StatelessWidget {
  final Map<String, dynamic> tx;
  final bool visible;
  const _TxCard({required this.tx, required this.visible});
  @override
  Widget build(BuildContext context) {
    final isCredit = tx['tx_type'] == 'credit';
    final isPayout = tx['tx_type'] == 'payout';
    final amount = double.tryParse(tx['amount_dh']?.toString() ?? '0') ?? 0.0;
    final desc = tx['description']?.toString() ?? 'Transaction';
    final rest = tx['restaurant_name']?.toString();
    final addr = tx['delivery_address']?.toString();
    DateTime? dt;
    try {
      dt = DateTime.parse(tx['created_at']?.toString() ?? '');
    } catch (_) {}
    final timeStr = dt != null ? DateFormat('dd/MM · HH:mm', 'fr').format(dt.toLocal()) : '—';
    final tint = isCredit ? AppColors.primary : AppColors.error;
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Panel(
            Row(children: [
              Icon(isCredit ? Icons.south_west : Icons.north_east, color: tint, size: 20),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(desc, style: Theme.of(context).textTheme.titleMedium),
                if (rest != null || addr != null)
                  Text(rest ?? addr!, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(timeStr, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))
              ])),
              const SizedBox(width: 8),
              Flexible(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(visible ? '${isCredit ? "+" : "−"}${dh(amount.abs())}' : '•••• DH',
                    style: TextStyle(color: tint, fontWeight: FontWeight.w700)),
                Text(
                    isCredit
                        ? 'Crédit'
                        : isPayout
                            ? 'Paiement'
                            : 'Débit',
                    style: const TextStyle(fontSize: 12))
              ]))
            ]),
            inset: 14));
  }
}

class _PayoutSheet extends StatelessWidget {
  final double balance;
  const _PayoutSheet({required this.balance});
  @override
  Widget build(BuildContext context) => DriverSheet(SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Demande de paiement', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            const Text('Solde disponible'),
            Text(dh(balance), style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 14),
            const Text(
                'Contactez votre responsable GO212 pour recevoir votre paiement en espèces ou par virement.'),
            const SizedBox(height: 20),
            PrimaryButton(
                label: 'Confirmer la demande',
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content:
                          Text('Contactez votre responsable GO212 pour finaliser la demande.')));
                })
          ])));
}
