import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
// flutter_map used as web-only fallback
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:latlong2/latlong.dart' as ll;
import 'package:driver_app/core/constants/app_colors.dart';

/// GO212 Map Widget
/// - Mobile (Android/iOS): Google Maps with premium custom markers
/// - Web (dev only): flutter_map fallback with OpenStreetMap tiles
class MapWidget extends StatefulWidget {
  final LatLng? driverPosition;
  final LatLng? destination;
  final List<LatLng> routePoints;
  final double zoom;
  final bool showControls;
  final void Function(GoogleMapController)? onMapCreated;
  /// When provided, camera will be fitted to these bounds after route loads.
  /// Pass RouteResult.bounds directly from RoutingService.
  final LatLngBounds? routeBounds;

  const MapWidget({
    super.key,
    this.driverPosition,
    this.destination,
    this.routePoints = const [],
    this.zoom = 15.0,
    this.showControls = false,
    this.onMapCreated,
    this.routeBounds,
  });

  @override
  State<MapWidget> createState() => _MapWidgetState();
}

class _MapWidgetState extends State<MapWidget> {
  GoogleMapController? _ctrl;
  fm.MapController? _webCtrl;
  BitmapDescriptor? _driverIcon;
  BitmapDescriptor? _destIcon;

  static const _casablanca = LatLng(33.5731, -7.5898);

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _webCtrl = fm.MapController();
    }
    _loadCustomMarkers();
  }

  @override
  void didUpdateWidget(MapWidget old) {
    super.didUpdateWidget(old);
    if (kIsWeb &&
        _webCtrl != null &&
        widget.driverPosition != null &&
        widget.driverPosition != old.driverPosition &&
        widget.routePoints.isEmpty) {
      _webCtrl!.move(
        ll.LatLng(
          widget.driverPosition!.latitude,
          widget.driverPosition!.longitude,
        ),
        widget.zoom,
      );
    }
    if (_ctrl == null) return;

    // 0. GPS just became ready (driver position arrived for first time)
    if (old.driverPosition == null && widget.driverPosition != null) {
      if (widget.routePoints.isNotEmpty || widget.routeBounds != null) {
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) _fitRoute();
        });
      } else {
        _ctrl!.animateCamera(
            CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom));
      }
      return;
    }

    // 1. Route just arrived → fit camera to show entire route
    if (widget.routePoints.isNotEmpty &&
        old.routePoints.isEmpty) {
      _fitRoute();
      return;
    }

    // 2. Route bounds changed (leg switch in GoEat)
    if (widget.routeBounds != null &&
        widget.routeBounds != old.routeBounds) {
      _fitRoute();
      return;
    }

    // 3. Driver moved (smooth follow only when NO route yet)
    if (widget.routePoints.isEmpty &&
        widget.driverPosition != null &&
        widget.driverPosition != old.driverPosition) {
      _ctrl!.animateCamera(
          CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom));
    }
  }

  /// Fit camera to show driver + destination + the full route polyline.
  Future<void> _fitRoute() async {
    if (_ctrl == null) return;

    // Prefer pre-computed bounds from Directions API
    if (widget.routeBounds != null) {
      await _ctrl!.animateCamera(
          CameraUpdate.newLatLngBounds(widget.routeBounds!, 72));
      return;
    }

    // Fall back: compute bounds from polyline points
    if (widget.routePoints.length >= 2) {
      double minLat = widget.routePoints.first.latitude;
      double maxLat = widget.routePoints.first.latitude;
      double minLng = widget.routePoints.first.longitude;
      double maxLng = widget.routePoints.first.longitude;
      for (final p in widget.routePoints) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }
      // Extend bounds to include driver position
      if (widget.driverPosition != null) {
        final d = widget.driverPosition!;
        if (d.latitude < minLat) minLat = d.latitude;
        if (d.latitude > maxLat) maxLat = d.latitude;
        if (d.longitude < minLng) minLng = d.longitude;
        if (d.longitude > maxLng) maxLng = d.longitude;
      }
      final bounds = LatLngBounds(
        southwest: LatLng(minLat, minLng),
        northeast: LatLng(maxLat, maxLng),
      );
      await _ctrl!.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 80));
    }
  }

  @override
  void dispose() {
    // GoogleMap owns its controller lifecycle; calling dispose() manually can
    // double-dispose on newer platform implementations.
    _webCtrl?.dispose();
    super.dispose();
  }

  /// Builds a premium circular marker bitmap via Canvas
  Future<BitmapDescriptor> _makeMarker({
    required Color bg,
    required Color iconColor,
    required IconData icon,
    double size = 80,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final r = size / 2;
    final paint = Paint()..color = bg;

    // Outer shadow ring
    canvas.drawCircle(
      Offset(r, r + 3),
      r * 0.88,
      Paint()..color = bg.withValues(alpha: 0.28)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    // Solid circle
    canvas.drawCircle(Offset(r, r), r * 0.82, paint);
    // White border
    canvas.drawCircle(
      Offset(r, r),
      r * 0.82,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Icon via TextPainter
    final tp = TextPainter(textDirection: TextDirection.ltr);
    tp.text = TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontSize: size * 0.38,
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        color: iconColor,
      ),
    );
    tp.layout();
    tp.paint(canvas, Offset(r - tp.width / 2, r - tp.height / 2));

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), (size + 6).toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    picture.dispose();
    tp.dispose();
    return BitmapDescriptor.bytes(bytes!.buffer.asUint8List());
  }

  Future<void> _loadCustomMarkers() async {
    if (kIsWeb) return; // web uses flutter_map custom widgets
    final driver = await _makeMarker(
      bg: AppColors.primary,
      iconColor: Colors.white,
      icon: Icons.navigation_rounded,
      size: 48,
    );
    final dest = await _makeMarker(
      bg: AppColors.danger,
      iconColor: Colors.white,
      icon: Icons.person_pin_circle_rounded,
      size: 48,
    );
    if (mounted) setState(() { _driverIcon = driver; _destIcon = dest; });
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.driverPosition ?? widget.destination ?? _casablanca;

    if (kIsWeb) {
      // ── Web fallback: flutter_map ─────────────────────────────
      final llCenter = ll.LatLng(center.latitude, center.longitude);
      return fm.FlutterMap(
        mapController: _webCtrl,
        options: fm.MapOptions(
          initialCenter: llCenter,
          initialZoom: widget.zoom,
          interactionOptions: fm.InteractionOptions(
            flags: widget.showControls
                ? fm.InteractiveFlag.all
                : fm.InteractiveFlag.none,
          ),
        ),
        children: [
          fm.TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'ma.go212.driver',
          ),
          if (widget.routePoints.isNotEmpty)
            fm.PolylineLayer(polylines: [
              fm.Polyline(
                points: widget.routePoints
                    .map((p) => ll.LatLng(p.latitude, p.longitude))
                    .toList(),
                strokeWidth: 5,
                color: AppColors.info,
                borderStrokeWidth: 2,
                borderColor: AppColors.info.withValues(alpha: 0.3),
              ),
            ]),
          fm.MarkerLayer(markers: [
            if (widget.driverPosition != null)
              fm.Marker(
                point: ll.LatLng(widget.driverPosition!.latitude,
                    widget.driverPosition!.longitude),
                width: 56,
                height: 64,
                child: _WebDriverMarker(),
              ),
            if (widget.destination != null)
              fm.Marker(
                point: ll.LatLng(widget.destination!.latitude,
                    widget.destination!.longitude),
                width: 44,
                height: 44,
                child: _WebDestMarker(),
              ),
          ]),
        ],
      );
    }

    // ── Mobile: Google Maps ────────────────────────────────────
    final Set<Marker> markers = {};
    if (widget.driverPosition != null) {
      markers.add(Marker(
        markerId: const MarkerId('driver'),
        position: widget.driverPosition!,
        icon: _driverIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        anchor: const Offset(0.5, 0.5),
        zIndexInt: 2,
        consumeTapEvents: false,
      ));
    }
    if (widget.destination != null) {
      markers.add(Marker(
        markerId: const MarkerId('destination'),
        position: widget.destination!,
        icon: _destIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        anchor: const Offset(0.5, 0.5),
        infoWindow: const InfoWindow(title: 'Client'),
        zIndexInt: 1,
      ));
    }

    final Set<Polyline> polylines = {};
    if (widget.routePoints.isNotEmpty) {
      // Glow underline
      polylines.add(Polyline(
        polylineId: const PolylineId('route_glow'),
        points: widget.routePoints,
        color: AppColors.info.withValues(alpha: 0.25),
        width: 12,
      ));
      // Main route
      polylines.add(Polyline(
        polylineId: const PolylineId('route'),
        points: widget.routePoints,
        color: AppColors.info,
        width: 5,
        patterns: const [],
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ));
    }

    final map = GoogleMap(
      initialCameraPosition: CameraPosition(
        target: center,
        zoom: widget.zoom,
      ),
      markers: markers,
      polylines: polylines,
      myLocationEnabled: false,      // custom marker is the sole indicator
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: widget.showControls,
      onMapCreated: (ctrl) {
        _ctrl = ctrl;
        widget.onMapCreated?.call(ctrl);
        // Immediately fit to route if we already have points
        if (widget.routePoints.isNotEmpty || widget.routeBounds != null) {
          Future.delayed(const Duration(milliseconds: 350), () {
            if (mounted) _fitRoute();
          });
        } else if (widget.driverPosition != null) {
          Future.delayed(
            const Duration(milliseconds: 200),
            () {
              if (!mounted || widget.driverPosition == null) return;
              ctrl.animateCamera(
                CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom),
              );
            },
          );
        }
      },
      style: _darkMapStyle,
    );

    // When no confirmed GPS yet, overlay a subtle pill so the driver
    // knows the app is acquiring their position.
    if (widget.driverPosition == null) {
      return Stack(children: [
        map,
        Positioned(
          bottom: 80, left: 0, right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 14, height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(Color(0xFF00FF88)),
                  ),
                ),
                SizedBox(width: 8),
                Text(
                  'Acquisition GPS...',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Inter',
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]);
    }

    return map;
  }
}

// ── Web marker widgets ──────────────────────────────────────────
class _WebDriverMarker extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 48, height: 48,
        decoration: BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(color: AppColors.primary.withValues(alpha: 0.4),
                blurRadius: 14, offset: const Offset(0, 4)),
          ],
        ),
        child: const Icon(Icons.navigation_rounded,
            color: Colors.white, size: 24),
      ),
      // Pin tail
      Container(width: 3, height: 8, color: AppColors.primary),
    ],
  );
}

class _WebDestMarker extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 40, height: 40,
    decoration: BoxDecoration(
      color: AppColors.danger,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: [
        BoxShadow(color: AppColors.danger.withValues(alpha: 0.3),
            blurRadius: 12),
      ],
    ),
    child: const Icon(Icons.person_pin_circle_rounded,
        color: Colors.white, size: 20),
  );
}

// ── Dark Google Maps style ─────────────────────────────────────
const String _darkMapStyle = '''[
  {"elementType":"geometry","stylers":[{"color":"#1d2c4d"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#8ec3b9"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#1a3646"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#304a7d"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#98a5be"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#0e1626"}]},
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]}
]''';
