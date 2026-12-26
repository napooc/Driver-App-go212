import 'dart:convert';
import 'package:driver_app/core/domain/history_models.dart';
import 'package:driver_app/core/network/driver_api_client.dart';

/// Fetches driver history across GoEat, GoWash, and GoRide independently.
///
/// One unavailable service never hides data from the other available services.
class HistoryRepository {
  HistoryRepository({DriverApiClient? apiClient})
      : _api = apiClient ?? DriverApiClient.instance;

  static final HistoryRepository instance = HistoryRepository();

  final DriverApiClient _api;

  Future<DriverHistorySnapshot> fetchHistory({
    String goEatStatusFilter = 'all',
  }) async {
    final goEatPath = '/api/goeat/driver/deliveries'
        '${goEatStatusFilter != 'all' ? '?status=$goEatStatusFilter' : ''}';

    final results = await Future.wait([
      _fetchList<GoEatDeliveryRecord>(
        goEatPath,
        GoEatDeliveryRecord.fromJson,
        (r) => r.createdAt,
        'Erreur GoEat',
      ),
      _fetchList<GoWashHistoryRecord>(
        '/api/v1/gowash/driver/bookings/history',
        GoWashHistoryRecord.fromJson,
        (r) => r.createdAt,
        'Erreur GoWash',
      ),
      _fetchList<GoRideHistoryRecord>(
        '/api/v1/goride/driver/bookings/history',
        GoRideHistoryRecord.fromJson,
        (r) => r.createdAt,
        'Erreur GoRide',
      ),
    ]);

    return DriverHistorySnapshot(
      goEat: results[0] as ServiceHistoryResult<GoEatDeliveryRecord>,
      goWash: results[1] as ServiceHistoryResult<GoWashHistoryRecord>,
      goRide: results[2] as ServiceHistoryResult<GoRideHistoryRecord>,
    );
  }

  Future<ServiceHistoryResult<T>> _fetchList<T>(
    String path,
    T Function(Map<String, dynamic>) fromJson,
    DateTime Function(T) dateOf,
    String fallbackError,
  ) async {
    try {
      final res = await _api.get(path, timeout: const Duration(seconds: 12));
      if (res.statusCode != 200) {
        return ServiceHistoryResult<T>(
          unavailable: true,
          errorMessage: '$fallbackError (${res.statusCode})',
        );
      }

      final decoded = jsonDecode(res.body);
      final rawList = decoded is Map && decoded['data'] is List
          ? decoded['data'] as List
          : const [];

      final items = rawList
          .whereType<Map>()
          .map((e) => fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => dateOf(b).compareTo(dateOf(a)));

      return ServiceHistoryResult<T>(items: items);
    } catch (_) {
      return ServiceHistoryResult<T>(
        unavailable: true,
        errorMessage: fallbackError,
      );
    }
  }
}
