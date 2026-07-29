import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

/// GO212 Geocoding Service — converts address strings to GPS coordinates.
/// Used as fallback when Mission objects lack coordinates (e.g. restaurant
/// without lat/lng in DB, or GoWash bookings with no client GPS).
class GeocodingService {
  GeocodingService._();
  static final instance = GeocodingService._();

  // Same key as RoutingService — requires Geocoding API enabled in GCP console
  static const _apiKey = 'AIzaSyBe7PFZQRt3aPieIUzolQsIsapQzwBYNZU';

  // Simple in-memory cache to avoid redundant API calls
  final Map<String, LatLng> _cache = {};

  /// Geocode an address string → LatLng.
  /// Returns null on failure (network error, no results, empty address).
  /// Biases results toward Casablanca, Morocco for better accuracy.
  Future<LatLng?> geocode(String address) async {
    if (address.isEmpty) return null;

    // Check cache first
    final cached = _cache[address];
    if (cached != null) return cached;

    try {
      final encoded = Uri.encodeComponent(address);
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=$encoded'
        '&region=ma'            // Bias toward Morocco
        '&language=fr'
        '&key=$_apiKey',
      );

      if (kDebugMode) debugPrint('📍 Geocoding: "$address"');

      final res = await http.get(url).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        if (kDebugMode) debugPrint('❌ Geocode HTTP ${res.statusCode}');
        return null;
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final status = data['status'] as String? ?? '';

      if (status != 'OK') {
        if (kDebugMode) {
          debugPrint('❌ Geocode status: $status '
              '(${data['error_message'] ?? ''})');
        }
        return null;
      }

      final results = data['results'] as List;
      if (results.isEmpty) {
        if (kDebugMode) debugPrint('⚠️ Geocode: no results for "$address"');
        return null;
      }

      final location = results[0]['geometry']['location'] as Map<String, dynamic>;
      final lat = (location['lat'] as num).toDouble();
      final lng = (location['lng'] as num).toDouble();
      final result = LatLng(lat, lng);

      if (kDebugMode) debugPrint('✅ Geocoded "$address" → $lat, $lng');

      // Cache the result
      _cache[address] = result;
      return result;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ Geocode error: $e');
      return null;
    }
  }

  /// Clear the cache (e.g. on logout)
  void clearCache() => _cache.clear();
}
