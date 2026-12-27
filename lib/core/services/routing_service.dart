import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// GO212 Routing Service — Google Directions API
/// Key: must have Directions API enabled. Restriction = "None" or "IP".
/// Do NOT use X-Android-Cert headers here — those are for Maps SDK only.
class RoutingService {
  RoutingService._();
  static final instance = RoutingService._();

  static const _apiKey = 'AIzaSyBe7PFZQRt3aPieIUzolQsIsapQzwBYNZU';

  /// Fetch driving route → decoded polyline points.
  Future<List<LatLng>> fetchRoute(LatLng origin, LatLng destination) async {
    final result = await fetchRouteWithSteps(origin, destination);
    return result.points;
  }

  /// Full route including turn-by-turn steps, ETA and distance.
  /// Retries once on transient error. No X-Android headers (those break
  /// plain HTTPS Directions calls — they are Maps SDK-only).
  Future<RouteResult> fetchRouteWithSteps(
      LatLng origin, LatLng destination) async {
    // Guard: skip trivially same-spot requests
    if (_isSameSpot(origin, destination)) {
      if (kDebugMode) debugPrint('⚠️  Route: origin ≈ destination, skip');
      return RouteResult.empty();
    }
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final result = await _doFetch(origin, destination);
        if (!result.isEmpty) return result;
        if (attempt == 0) await Future.delayed(const Duration(seconds: 2));
      } catch (e) {
        if (kDebugMode) debugPrint('❌ RoutingService attempt $attempt: $e');
        if (attempt == 0) await Future.delayed(const Duration(seconds: 2));
      }
    }
    return RouteResult.empty();
  }

  Future<RouteResult> _doFetch(LatLng origin, LatLng destination) async {
    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/directions/json'
      '?origin=${origin.latitude},${origin.longitude}'
      '&destination=${destination.latitude},${destination.longitude}'
      '&mode=driving'
      '&language=fr'
      '&alternatives=false'
      '&key=$_apiKey',
    );
    if (kDebugMode) {
      debugPrint('🗺️ Directions: ${origin.latitude},${origin.longitude}'
          ' → ${destination.latitude},${destination.longitude}');
    }
    // ⚠️  Plain GET — no X-Android-* headers.
    // Those headers only validate Maps SDK (mobile) API keys, NOT server-side
    // Directions keys. Sending them causes REQUEST_DENIED silently.
    final res = await http.get(url).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      if (kDebugMode) debugPrint('❌ Directions HTTP ${res.statusCode}');
      return RouteResult.empty();
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final status = data['status'] as String? ?? '';
    if (status != 'OK') {
      if (kDebugMode) {
        debugPrint('❌ Directions status: $status '
            '(${data['error_message'] ?? ''})  body: ${res.body.substring(0, res.body.length.clamp(0, 200))}');
      }
      return RouteResult.empty();
    }
    final routeData = (data['routes'] as List).first as Map<String, dynamic>;
    final leg = (routeData['legs'] as List).first as Map<String, dynamic>;

    // Decode overview polyline
    final encoded = routeData['overview_polyline']['points'] as String;
    final points = _decodePolyline(encoded);

    // Parse turn-by-turn steps (including GPS start point for proximity)
    final rawSteps = leg['steps'] as List;
    final steps = rawSteps.map((s) {
      final html = (s['html_instructions'] as String?) ?? '';
      final startLoc = s['start_location'] as Map<String, dynamic>;
      return RouteStep(
        text: _stripHtml(html),
        maneuver: (s['maneuver'] as String?) ?? '',
        distanceText: ((s['distance'] as Map)['text'] as String?) ?? '',
        durationText: ((s['duration'] as Map)['text'] as String?) ?? '',
        startLat: (startLoc['lat'] as num).toDouble(),
        startLng: (startLoc['lng'] as num).toDouble(),
      );
    }).toList();

    final etaMinutes = ((leg['duration']['value'] as int) / 60).ceil();
    final distanceKm =
        ((leg['distance']['value'] as int) / 1000).toStringAsFixed(1);

    // Bounding box for camera fitBounds after route render
    final bounds = routeData['bounds'] as Map<String, dynamic>;
    final ne = bounds['northeast'] as Map<String, dynamic>;
    final sw = bounds['southwest'] as Map<String, dynamic>;
    final routeBounds = LatLngBounds(
      southwest:
          LatLng((sw['lat'] as num).toDouble(), (sw['lng'] as num).toDouble()),
      northeast:
          LatLng((ne['lat'] as num).toDouble(), (ne['lng'] as num).toDouble()),
    );

    if (kDebugMode) {
      debugPrint('✅ Route: ${points.length} pts | $etaMinutes min | '
          '$distanceKm km | ${steps.length} steps');
    }
    return RouteResult(
      points: points,
      steps: steps,
      etaMinutes: etaMinutes,
      distanceKm: distanceKm,
      bounds: routeBounds,
    );
  }

  bool _isSameSpot(LatLng a, LatLng b) =>
      (a.latitude - b.latitude).abs() < 0.0001 &&
      (a.longitude - b.longitude).abs() < 0.0001;

  /// Strip HTML tags from Google's instruction strings
  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
  }

  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    final int len = encoded.length;
    int lat = 0, lng = 0;
    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlat = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lat += dlat;
      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      final dlng = ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      lng += dlng;
      points.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return points;
  }
}

// ── Data classes ────────────────────────────────────────────────

class RouteResult {
  final List<LatLng> points;
  final List<RouteStep> steps;
  final int etaMinutes;
  final String distanceKm;
  /// Null only on empty/error results. Use for camera fitBounds.
  final LatLngBounds? bounds;

  RouteResult({
    required this.points,
    required this.steps,
    required this.etaMinutes,
    required this.distanceKm,
    this.bounds,
  });

  factory RouteResult.empty() =>
      RouteResult(points: [], steps: [], etaMinutes: 0, distanceKm: '0');

  bool get isEmpty => points.isEmpty;
}

class RouteStep {
  final String text;
  final String maneuver; // 'turn-left', 'turn-right', 'straight', etc.
  final String distanceText;
  final String durationText;
  /// GPS coordinate of this step's start — used for proximity auto-advance.
  final double startLat;
  final double startLng;

  const RouteStep({
    required this.text,
    required this.maneuver,
    required this.distanceText,
    required this.durationText,
    this.startLat = 0,
    this.startLng = 0,
  });

  LatLng get startPosition => LatLng(startLat, startLng);

  /// Maps Google maneuver string to a Material icon
  IconData get icon {
    switch (maneuver) {
      case 'turn-left':
      case 'turn-sharp-left':
      case 'uturn-left':
        return Icons.turn_left_rounded;
      case 'turn-right':
      case 'turn-sharp-right':
      case 'uturn-right':
        return Icons.turn_right_rounded;
      case 'turn-slight-left':
        return Icons.turn_slight_left_rounded;
      case 'turn-slight-right':
        return Icons.turn_slight_right_rounded;
      case 'roundabout-left':
      case 'roundabout-right':
        return Icons.roundabout_left_rounded;
      case 'ramp-left':
        return Icons.turn_left_rounded;
      case 'ramp-right':
        return Icons.turn_right_rounded;
      case 'merge':
      case 'fork-left':
      case 'fork-right':
        return Icons.fork_left_rounded;
      case 'ferry':
        return Icons.directions_ferry_rounded;
      default:
        return Icons.straight_rounded;
    }
  }
}
