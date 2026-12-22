import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/core/services/routing_service.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

/// Full-screen GPS navigation with real Google Directions
/// + deep-link launcher for Waze, Google Maps, Apple Maps, etc.
class NavigationMapScreen extends StatefulWidget {
  final Mission mission;
  final LatLng? driverPos; // pre-seeded driver position
  final LatLng? clientPos; // pre-seeded client position

  const NavigationMapScreen({
    super.key,
    required this.mission,
    this.driverPos,
    this.clientPos,
  });

  @override
  State<NavigationMapScreen> createState() => _NavigationMapScreenState();
}

class _NavigationMapScreenState extends State<NavigationMapScreen> {
  bool _gpsReady = false;
  LatLng _driverPos = const LatLng(33.5731, -7.5898); // Casablanca fallback
  LatLng? _clientPos;

  List<LatLng> _routePoints = [];
  List<RouteStep> _steps = [];
  int _currentStep = 0;
  int _etaMinutes = 0;
  String _distanceKm = '0';

  StreamSubscription<Position>? _gpsSub;
  bool _routeFetching = false;
  DateTime? _lastRouteFetch;

  @override
  void initState() {
    super.initState();
    // Seed positions from caller if available
    if (widget.driverPos != null) _driverPos = widget.driverPos!;
    if (widget.clientPos != null) {
      _clientPos = widget.clientPos!;
    } else if (widget.mission.clientLat != null && widget.mission.clientLng != null) {
      _clientPos = LatLng(widget.mission.clientLat!, widget.mission.clientLng!);
    }

    _startGps();
    // Fetch immediately if client pos is available (uses Casablanca as temporary origin,
    // but _fetchRoute guards with _gpsReady so it waits for real GPS)
    if (_clientPos != null) _fetchRoute();
  }

  @override
  void dispose() {
    _gpsSub?.cancel();
    super.dispose();
  }

  // ── GPS stream ──────────────────────────────────────────────────
  Future<void> _startGps() async {
    final ok = await DriverSocketService.instance.requestLocationPermission();
    if (!ok || !mounted) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high, timeLimit: const Duration(seconds: 15));
      if (mounted) {
        setState(() {
          _driverPos = LatLng(pos.latitude, pos.longitude);
          _gpsReady = true;
        });
      }
      if (_clientPos != null && _routePoints.isEmpty) _fetchRoute();

      _gpsSub = Geolocator.getPositionStream(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
      ).listen((p) {
        if (!mounted) return;
        setState(() {
          _driverPos = LatLng(p.latitude, p.longitude);
          _gpsReady = true;
        });
        // Refresh route every 60s or if route empty
        if (_clientPos != null &&
            (_routePoints.isEmpty ||
                _lastRouteFetch == null ||
                DateTime.now().difference(_lastRouteFetch!).inSeconds > 60)) {
          _fetchRoute();
        }
        // Advance step automatically based on proximity
        _autoAdvanceStep();
      });
    } catch (e) {
      if (kDebugMode) debugPrint('NavMap GPS error: $e');
      // Fallback to last-known
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && mounted) {
          setState(() {
            _driverPos = LatLng(last.latitude, last.longitude);
            _gpsReady = true;
          });
          if (_clientPos != null && _routePoints.isEmpty) _fetchRoute();
        }
      } catch (_) {}
    }
  }

  // ── Google Directions fetch ─────────────────────────────────────
  Future<void> _fetchRoute() async {
    if (_clientPos == null || _routeFetching) return;
    if (!_gpsReady) return; // wait for real GPS before fetching route
    _routeFetching = true;
    _lastRouteFetch = DateTime.now();
    final result = await RoutingService.instance.fetchRouteWithSteps(_driverPos, _clientPos!);
    _routeFetching = false;
    if (!mounted) return;
    if (!result.isEmpty) {
      setState(() {
        _routePoints = result.points;
        _steps = result.steps;
        _etaMinutes = result.etaMinutes;
        _distanceKm = result.distanceKm;
        _currentStep = 0;
      });
    }
  }

  // ── Auto-advance step when driver is close to next waypoint ────
  void _autoAdvanceStep() {
    if (_steps.isEmpty || _currentStep >= _steps.length - 1) return;
    if (_routePoints.isEmpty) return;

    // Approx distance check using lat/lng delta (1° ≈ 111km)
    final stepFraction = (_currentStep + 1) / _steps.length.toDouble();
    final waypointIndex = (stepFraction * (_routePoints.length - 1)).floor();
    final wp = _routePoints[waypointIndex];

    final dlat = (_driverPos.latitude - wp.latitude).abs();
    final dlng = (_driverPos.longitude - wp.longitude).abs();
    final approxMeters = (dlat + dlng) * 111000;

    if (approxMeters < 60 && mounted) {
      setState(() => _currentStep = (_currentStep + 1).clamp(0, _steps.length - 1));
    }
  }

  // ── Open in external navigation app ────────────────────────────
  void _showOpenInSheet() {
    if (_clientPos == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Position client non encore reçue...'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    final lat = _clientPos!.latitude;
    final lng = _clientPos!.longitude;
    final label = Uri.encodeComponent(widget.mission.clientName);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _OpenInSheet(lat: lat, lng: lng, label: label),
    );
  }

  // ── Current instruction ─────────────────────────────────────────
  RouteStep? get _currentInstruction =>
      _steps.isNotEmpty ? _steps[_currentStep.clamp(0, _steps.length - 1)] : null;

  @override
  Widget build(BuildContext context) {
    final instr = _currentInstruction;

    return Scaffold(
      body: Stack(children: [
        // Full-screen live map
        Positioned.fill(
          child: MapWidget(
            driverPosition: _gpsReady ? _driverPos : null,
            destination: _clientPos,
            routePoints: _routePoints.isNotEmpty
                ? _routePoints
                : (_clientPos != null && _gpsReady ? [_driverPos, _clientPos!] : []),
            zoom: 16.0,
            showControls: true,
          ),
        ),

        // ── Top instruction banner ────────────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 10,
          left: 16,
          right: 16,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: Container(
              key: ValueKey(_currentStep),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 16,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: Row(children: [
                // Maneuver icon
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    instr?.icon ?? Icons.navigation_rounded,
                    color: const Color(0xFF15803D),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    _routePoints.isEmpty ? 'Chargement de la route...' : 'NAVIGATION EN DIRECT',
                    style: GoogleFonts.inter(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF15803D),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    instr?.text ??
                        (_clientPos == null
                            ? 'En attente de la position client...'
                            : 'Calcul du meilleur itinéraire...'),
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                      height: 1.35,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (instr != null && instr.distanceText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${instr.distanceText} · ${instr.durationText}',
                        style: GoogleFonts.inter(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500),
                      ),
                    ),
                ])),

                // Step counter
                if (_steps.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.text.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_currentStep + 1}/${_steps.length}',
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
              ]),
            ),
          ),
        ),

        // ── Back button ───────────────────────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 78,
          left: 16,
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12)],
              ),
              child: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.text),
            ),
          ),
        ),

        // ── Open in external app ──────────────────────────────────
        Positioned(
          top: MediaQuery.of(context).padding.top + 78,
          right: 16,
          child: GestureDetector(
            onTap: _showOpenInSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 10)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.open_in_new_rounded, color: Color(0xFF15803D), size: 16),
                const SizedBox(width: 6),
                Text('Ouvrir dans...',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.text)),
              ]),
            ),
          ),
        ),

        // ── Bottom stats bar ──────────────────────────────────────
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(context).padding.bottom + 18),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, -6))
              ],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Client + service row
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: widget.mission.service.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(widget.mission.service.label,
                      style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: widget.mission.service.color)),
                ),
                const Spacer(),
                Text(widget.mission.clientName,
                    style: GoogleFonts.inter(
                        fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text)),
              ]),
              const SizedBox(height: 14),
              const Divider(height: 1, color: AppColors.divider),
              const SizedBox(height: 14),

              // ETA · Distance · Price stats
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                _stat(
                  _etaMinutes > 0 ? '$_etaMinutes min' : '${widget.mission.estimatedMinutes} min',
                  'ARRIVÉE',
                  Icons.schedule_rounded,
                  AppColors.primary,
                ),
                _stat(
                  _distanceKm != '0' ? '$_distanceKm km' : '${widget.mission.distance} km',
                  'DISTANCE',
                  Icons.straighten_rounded,
                  AppColors.info,
                ),
                _stat(
                  '${widget.mission.price.toStringAsFixed(0)} MAD',
                  'GAIN',
                  Icons.payments_rounded,
                  AppColors.success,
                ),
              ]),
              const SizedBox(height: 18),

              // Action buttons
              Row(children: [
                // Close
                SizedBox(
                  width: 56,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.danger.withValues(alpha: 0.1),
                      foregroundColor: AppColors.danger,
                      elevation: 0,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Icon(Icons.close_rounded, size: 22),
                  ),
                ),
                const SizedBox(width: 12),
                // Return to live tracking
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.navigation_rounded, color: Colors.white, size: 18),
                      label: Text('Live Tracking',
                          style: GoogleFonts.inter(
                              fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stat(String value, String label, IconData icon, Color color) => Column(children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(value,
              style: GoogleFonts.inter(
                  fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
        ]),
        const SizedBox(height: 2),
        Text(label,
            style: GoogleFonts.inter(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: AppColors.textHint,
                letterSpacing: 0.5)),
      ]);
}

// ── "Open in..." Navigation App Sheet ───────────────────────────
class _OpenInSheet extends StatelessWidget {
  final double lat, lng;
  final String label;

  const _OpenInSheet({
    required this.lat,
    required this.lng,
    required this.label,
  });

  Future<void> _launch(String urlStr) async {
    final uri = Uri.parse(urlStr);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (kDebugMode) {
      debugPrint('Cannot launch: $urlStr');
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = [
      _NavApp(
        name: 'Waze',
        subtitle: 'Navigation communautaire',
        icon: Icons.directions_rounded,
        color: const Color(0xFF1DA1F2),
        url: 'waze://?ll=$lat,$lng&navigate=yes&zoom=17',
        fallback: 'https://waze.com/ul?ll=$lat,$lng&navigate=yes',
      ),
      _NavApp(
        name: 'Google Maps',
        subtitle: 'Itinéraire Google',
        icon: Icons.map_rounded,
        color: const Color(0xFF4285F4),
        url: 'google.navigation:q=$lat,$lng&mode=d',
        fallback: 'https://maps.google.com/maps?daddr=$lat,$lng',
      ),
      _NavApp(
        name: 'Plans (Apple Maps)',
        subtitle: 'Navigation Apple',
        icon: Icons.map_outlined,
        color: const Color(0xFF34A853),
        url: 'maps://?daddr=$lat,$lng',
        fallback: 'http://maps.apple.com/?daddr=$lat,$lng',
      ),
      _NavApp(
        name: 'Autres apps',
        subtitle: 'OsmAnd, HERE, TomTom...',
        icon: Icons.open_in_new_rounded,
        color: AppColors.textSecondary,
        url: 'geo:$lat,$lng?q=$lat,$lng($label)',
        fallback: 'https://maps.google.com/maps?daddr=$lat,$lng',
      ),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).padding.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Handle
        Container(
          width: 38,
          height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration:
              BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)),
        ),

        Text('Ouvrir la destination dans...',
            style: GoogleFonts.outfit(
                fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
        const SizedBox(height: 6),
        Text('${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
            style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
        const SizedBox(height: 20),

        ...apps.map((app) => GestureDetector(
              onTap: () async {
                Navigator.pop(context);
                // Try deep link first, fall back to browser
                final uri = Uri.parse(app.url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } else {
                  await _launch(app.fallback);
                }
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: app.color.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: app.color.withValues(alpha: 0.15)),
                ),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: app.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(app.icon, color: app.color, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(app.name,
                        style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.text)),
                    Text(app.subtitle,
                        style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
                  ])),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textHint, size: 20),
                ]),
              ),
            )),
      ]),
    );
  }
}

class _NavApp {
  final String name, subtitle, url, fallback;
  final IconData icon;
  final Color color;
  const _NavApp({
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.url,
    required this.fallback,
  });
}
