import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// GO212 Routing Service — Google Directions API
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
  Future<RouteResult> fetchRouteWithSteps(
      LatLng origin, LatLng destination) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}'
        '&mode=driving'
        '&language=fr'
        '&key=$_apiKey',
      );
      final res = await http.get(url, headers: {
        'X-Android-Package': 'com.go212.drivera',
        'X-Android-Cert': '16:0E:D2:1C:98:E8:A5:76:C8:A7:FE:FB:B0:77:82:B1:12:43:DE:88',
      }).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        if (kDebugMode) debugPrint('❌ Directions API ${res.statusCode}');
        return RouteResult.empty();
      }
      final data = jsonDecode(res.body);
      if (data['status'] != 'OK') {
        if (kDebugMode) debugPrint('❌ Directions status: ${data["status"]}');
        return RouteResult.empty();
      }
      final routeData = data['routes'][0];
      final leg = routeData['legs'][0];

      // Decode polyline
      final encoded =
          routeData['overview_polyline']['points'] as String;
      final points = _decodePolyline(encoded);

      // Parse steps
      final rawSteps = leg['steps'] as List;
      final steps = rawSteps.map((s) {
        final html = s['html_instructions'] as String? ?? '';
        final text = _stripHtml(html);
        final maneuver = s['maneuver'] as String? ?? '';
        return RouteStep(
          text: text,
          maneuver: maneuver,
          distanceText: (s['distance'] as Map)['text'] as String? ?? '',
          durationText: (s['duration'] as Map)['text'] as String? ?? '',
        );
      }).toList();

      // ETA + total distance
      final etaMinutes = ((leg['duration']['value'] as int) / 60).ceil();
      final distanceKm =
          ((leg['distance']['value'] as int) / 1000).toStringAsFixed(1);

      if (kDebugMode) {
        debugPrint(
            '✅ Route: ${points.length} pts, $etaMinutes min, ${steps.length} steps');
      }

      return RouteResult(
        points: points,
        steps: steps,
        etaMinutes: etaMinutes,
        distanceKm: distanceKm,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ RoutingService error: $e');
      return RouteResult.empty();
    }
  }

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

  RouteResult({
    required this.points,
    required this.steps,
    required this.etaMinutes,
    required this.distanceKm,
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

  const RouteStep({
    required this.text,
    required this.maneuver,
    required this.distanceText,
    required this.durationText,
  });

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
