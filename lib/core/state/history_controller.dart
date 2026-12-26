import 'package:driver_app/core/domain/history_models.dart';
import 'package:driver_app/core/repositories/history_repository.dart';
import 'package:flutter/foundation.dart';

/// UI-agnostic controller powering the History screen.
///
/// The presentation layer can be completely replaced while keeping this
/// loading, sorting, filtering, and partial-failure logic untouched.
class HistoryController extends ChangeNotifier {
  HistoryController({HistoryRepository? repository})
      : _repository = repository ?? HistoryRepository.instance;

  final HistoryRepository _repository;

  bool _loading = true;
  String? _error;
  String _statusFilter = 'all';
  DriverHistorySnapshot _snapshot = const DriverHistorySnapshot();

  bool get loading => _loading;
  String? get error => _error;
  String get statusFilter => _statusFilter;
  DriverHistorySnapshot get snapshot => _snapshot;

  int get totalCount => _snapshot.totalCount;
  double get totalEarned => _snapshot.totalEarned;

  bool isUnavailable(int tabIndex) => switch (tabIndex) {
        0 => _snapshot.goEat.unavailable,
        1 => _snapshot.goWash.unavailable,
        2 => _snapshot.goRide.unavailable,
        _ => false,
      };

  String? errorForTab(int tabIndex) => switch (tabIndex) {
        0 => _snapshot.goEat.errorMessage,
        1 => _snapshot.goWash.errorMessage,
        2 => _snapshot.goRide.errorMessage,
        _ => null,
      };

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final snap = await _repository.fetchHistory(
        goEatStatusFilter: _statusFilter,
      );
      _snapshot = snap;
      _error = snap.allUnavailable
          ? 'Impossible de charger l\'historique. Réessayez.'
          : null;
    } catch (_) {
      _error = 'Erreur réseau. Impossible de charger l\'historique.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setStatusFilter(String filter) async {
    if (_statusFilter == filter) return;
    _statusFilter = filter;
    await load();
  }
}
