import 'package:driver_app/core/domain/wallet_models.dart';
import 'package:driver_app/core/repositories/wallet_repository.dart';
import 'package:flutter/foundation.dart';

/// UI-agnostic controller powering the Wallet screen.
class WalletController extends ChangeNotifier {
  WalletController({WalletRepository? repository})
      : _repository = repository ?? WalletRepository.instance;

  final WalletRepository _repository;

  bool _loading = true;
  bool _refreshing = false;
  bool _showBalance = true;
  String? _error;
  WalletSummary _summary = const WalletSummary();

  bool get loading => _loading;
  bool get refreshing => _refreshing;
  bool get showBalance => _showBalance;
  String? get error => _error;
  WalletSummary get summary => _summary;

  void toggleShowBalance() {
    _showBalance = !_showBalance;
    notifyListeners();
  }

  Future<void> load({bool silent = false}) async {
    if (silent) {
      _refreshing = true;
    } else {
      _loading = true;
    }
    _error = null;
    notifyListeners();

    try {
      _summary = await _repository.fetchWallet();
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _loading = false;
      _refreshing = false;
      notifyListeners();
    }
  }
}
