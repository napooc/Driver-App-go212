// Pure Dart domain models for driver wallet balances and ledger transactions.

enum WalletTxKind { credit, payout, debit }

class WalletTransaction {
  const WalletTransaction({
    required this.txType,
    required this.kind,
    required this.amountDh,
    required this.description,
    this.restaurantName,
    this.deliveryAddress,
    this.createdAt,
  });

  final String txType;
  final WalletTxKind kind;
  final double amountDh;
  final String description;
  final String? restaurantName;
  final String? deliveryAddress;
  final DateTime? createdAt;

  /// Parses a transaction row from `/api/goeat/driver/wallet`.
  ///
  /// Maps both backend `'earning'` and legacy `'credit'` types to
  /// [WalletTxKind.credit], preserving `'payout'` as [WalletTxKind.payout].
  factory WalletTransaction.fromJson(Map<String, dynamic> j) {
    final type = j['tx_type']?.toString().toLowerCase() ?? '';
    final amount = double.tryParse(j['amount_dh']?.toString() ?? '0') ?? 0.0;
    final WalletTxKind kind;
    if (type == 'earning' || type == 'credit') {
      kind = WalletTxKind.credit;
    } else if (type == 'payout') {
      kind = WalletTxKind.payout;
    } else if (type == 'adjustment' && amount > 0) {
      kind = WalletTxKind.credit;
    } else {
      kind = WalletTxKind.debit;
    }

    return WalletTransaction(
      txType: type,
      kind: kind,
      amountDh: amount,
      description: j['description']?.toString() ?? 'Transaction',
      restaurantName: j['restaurant_name']?.toString(),
      deliveryAddress: j['delivery_address']?.toString(),
      createdAt: j['created_at'] != null
          ? DateTime.tryParse(j['created_at'].toString())
          : null,
    );
  }
}

class WalletSummary {
  const WalletSummary({
    this.balanceDh = 0,
    this.totalEarnedDh = 0,
    this.totalPaidDh = 0,
    this.transactions = const [],
  });

  final double balanceDh;
  final double totalEarnedDh;
  final double totalPaidDh;
  final List<WalletTransaction> transactions;

  factory WalletSummary.fromJson(Map<String, dynamic> data) {
    final rawList = (data['transactions'] as List?) ?? const [];
    return WalletSummary(
      balanceDh: (data['balance_dh'] as num? ?? 0).toDouble(),
      totalEarnedDh: (data['total_earned'] as num? ?? 0).toDouble(),
      totalPaidDh: (data['total_paid'] as num? ?? 0).toDouble(),
      transactions: rawList
          .whereType<Map>()
          .map((e) => WalletTransaction.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}
