import 'dart:convert';
import 'package:driver_app/core/domain/wallet_models.dart';
import 'package:driver_app/core/network/driver_api_client.dart';

/// Fetches the driver's wallet balance and ledger transactions.
class WalletRepository {
  WalletRepository({DriverApiClient? apiClient})
      : _api = apiClient ?? DriverApiClient.instance;

  static final WalletRepository instance = WalletRepository();

  final DriverApiClient _api;

  Future<WalletSummary> fetchWallet() async {
    final res = await _api.get(
      '/api/goeat/driver/wallet',
      timeout: const Duration(seconds: 10),
    );
    if (res.statusCode != 200) {
      throw Exception('Impossible de charger le portefeuille (${res.statusCode}).');
    }

    final decoded = jsonDecode(res.body);
    final data = decoded is Map ? decoded['data'] : null;
    if (data is! Map) {
      throw Exception('Réponse invalide du serveur.');
    }
    return WalletSummary.fromJson(Map<String, dynamic>.from(data));
  }
}
