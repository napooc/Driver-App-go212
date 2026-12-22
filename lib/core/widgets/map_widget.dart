import 'dart:ui' as ui;
import 'package:flutter/material.dart';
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
  final EdgeInsets insets;
  final void Function(GoogleMapController)? onMapCreated;

  /// When provided, camera will be fitted to these bounds after route loads.
  /// Pass RouteResult.bounds directly from RoutingService.
  final LatLngBounds? routeBounds;

  const MapWidget({
    super.key,
    this.locating = true,
    this.insets = EdgeInsets.zero,
    this.driverPosition,
    this.destination,
    this.routePoints = const [],
    this.zoom = 15.0,
    this.showControls = false,
    this.onMapCreated,
    this.routeBounds,
  });
// Default city only supplies a viewport. It is never a driver fix.
  LatLng get initialCenter => driverPosition ?? destination ?? const LatLng(33.5731, -7.5898);
  final bool locating;
  @override
  State<MapWidget> createState() => _MapWidgetState();
}

class _MapWidgetState extends State<MapWidget> {
  late final _web = fm.MapController();
  GoogleMapController? _ctrl;
  BitmapDescriptor? _driverIcon;
  BitmapDescriptor? _destIcon;

  @override
  void initState() {
    super.initState();
    _loadCustomMarkers();
  }

  @override
  void didUpdateWidget(MapWidget old) {
    super.didUpdateWidget(old);
    if (kIsWeb && widget.driverPosition != null && old.driverPosition != widget.driverPosition) {
      final p = widget.driverPosition!;
      _web.move(ll.LatLng(p.latitude, p.longitude), widget.zoom);
    }
    if (_ctrl == null) return;

    // 0. GPS just became ready (driver position arrived for first time)
    if (old.driverPosition == null && widget.driverPosition != null) {
      if (widget.routePoints.isNotEmpty || widget.routeBounds != null) {
        // Route already loaded — fit bounds to show everything
        Future.delayed(const Duration(milliseconds: 200), _fitRoute);
      } else {
        // No route yet — snap to real driver position
        _ctrl!.animateCamera(CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom));
      }
      return;
    }

    // 1. Route just arrived → fit camera to show entire route
    if (widget.routePoints.isNotEmpty && old.routePoints.isEmpty) {
      _fitRoute();
      return;
    }

    // 2. Route bounds changed (leg switch in GoEat)
    if (widget.routeBounds != null && widget.routeBounds != old.routeBounds) {
      _fitRoute();
      return;
    }

    // 3. Driver moved (smooth follow only when NO route yet)
    if (widget.routePoints.isEmpty &&
        widget.driverPosition != null &&
        widget.driverPosition != old.driverPosition) {
      _ctrl!.animateCamera(CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom));
    }
  }

  /// Fit camera to show driver + destination + the full route polyline.
  Future<void> _fitRoute() async {
    if (_ctrl == null) return;

    // Prefer pre-computed bounds from Directions API
    if (widget.routeBounds != null) {
      await _ctrl!.animateCamera(CameraUpdate.newLatLngBounds(widget.routeBounds!, 72));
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
      await _ctrl!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
    }
  }

  @override
  void dispose() {
    if (kIsWeb) _web.dispose();
    _ctrl = null;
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
      Paint()
        ..color = bg.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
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
    final img = await picture.toImage(size.toInt(), size.toInt());
    picture.dispose();
    tp.dispose();
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), width: 48, height: 48);
  }

  Future<void> _loadCustomMarkers() async {
    if (kIsWeb) return; // web uses flutter_map custom widgets
    final driver = await _makeMarker(
      bg: AppColors.primary,
      iconColor: Colors.white,
      icon: Icons.navigation_rounded,
      size: 144,
    );
    final dest = await _makeMarker(
      bg: AppColors.primaryDark,
      iconColor: Colors.white,
      icon: Icons.person_pin_circle_rounded,
      size: 144,
    );
    if (mounted) {
      setState(() {
        _driverIcon = driver;
        _destIcon = dest;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.initialCenter;

    if (kIsWeb) {
      // ── Web fallback: flutter_map ─────────────────────────────
      final llCenter = ll.LatLng(center.latitude, center.longitude);
      return fm.FlutterMap(
        mapController: _web,
        options: fm.MapOptions(
          initialCenter: llCenter,
          initialZoom: widget.zoom,
          interactionOptions: fm.InteractionOptions(
            flags: widget.showControls ? fm.InteractiveFlag.all : fm.InteractiveFlag.none,
          ),
        ),
        children: [
          ColorFiltered(
              colorFilter: const ColorFilter.matrix(
                  [.21, .72, .07, 0, 0, .21, .72, .07, 0, 0, .21, .72, .07, 0, 0, 0, 0, 0, 1, 0]),
              child: fm.TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'ma.go212.driver',
              )),
          if (widget.routePoints.isNotEmpty)
            fm.PolylineLayer(polylines: [
              fm.Polyline(
                points: widget.routePoints.map((p) => ll.LatLng(p.latitude, p.longitude)).toList(),
                strokeWidth: 5,
                color: AppColors.primary,
                borderStrokeWidth: 2,
                borderColor: AppColors.primary.withValues(alpha: 0.3),
              ),
            ]),
          fm.MarkerLayer(markers: [
            if (widget.driverPosition != null)
              fm.Marker(
                point: ll.LatLng(widget.driverPosition!.latitude, widget.driverPosition!.longitude),
                width: 56,
                height: 64,
                child: _WebDriverMarker(),
              ),
            if (widget.destination != null)
              fm.Marker(
                point: ll.LatLng(widget.destination!.latitude, widget.destination!.longitude),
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
        infoWindow: const InfoWindow(title: 'Ma position'),
      ));
    }
    if (widget.destination != null) {
      markers.add(Marker(
        markerId: const MarkerId('destination'),
        position: widget.destination!,
        icon: _destIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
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
        color: AppColors.primary.withValues(alpha: 0.25),
        width: 12,
      ));
      // Main route
      polylines.add(Polyline(
        polylineId: const PolylineId('route'),
        points: widget.routePoints,
        color: AppColors.primary,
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
      myLocationEnabled: false, // custom marker is the sole indicator
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: widget.showControls,
      onMapCreated: (ctrl) {
        _ctrl = ctrl;
        widget.onMapCreated?.call(ctrl);
        // Immediately fit to route if we already have points
        if (widget.routePoints.isNotEmpty || widget.routeBounds != null) {
          Future.delayed(const Duration(milliseconds: 350), _fitRoute);
        } else if (widget.driverPosition != null) {
          // No route yet — at least centre on driver
          Future.delayed(const Duration(milliseconds: 200), () {
            if (mounted &&
                widget.driverPosition != null &&
                widget.routePoints.isEmpty &&
                widget.routeBounds == null) {
              ctrl.animateCamera(CameraUpdate.newLatLngZoom(widget.driverPosition!, widget.zoom));
            }
          });
        }
      },
      style: _streetStyle, padding: widget.insets,
    );

    // When no confirmed GPS yet, overlay a subtle pill so the driver
    // knows the app is acquiring their position.
    return Stack(fit: StackFit.expand, children: [
      map,
      if (widget.locating && widget.driverPosition == null)
        Positioned(
          bottom: widget.insets.bottom + 16,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
                SizedBox(width: 8),
                Text(
                  'Acquisition GPS...',
                  style: TextStyle(
                    color: AppColors.text,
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
}

// ── Web marker widgets ──────────────────────────────────────────
class _WebDriverMarker extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: [
                BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 24),
          ),
          // Pin tail
          Container(width: 3, height: 8, color: AppColors.primary),
        ],
      );
}

class _WebDestMarker extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppColors.primaryDark,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(color: AppColors.primaryDark.withValues(alpha: 0.3), blurRadius: 12),
          ],
        ),
        child: const Icon(Icons.person_pin_circle_rounded, color: Colors.white, size: 20),
      );
}

const _streetStyle = '''[
{"stylers":[{"saturation":-100}]},
{"elementType":"geometry","stylers":[{"color":"#eeeeee"}]},
{"elementType":"labels.text.fill","stylers":[{"color":"#626262"}]},
{"elementType":"labels.text.stroke","stylers":[{"color":"#ffffff"}]},
{"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
{"featureType":"road.arterial","elementType":"geometry.stroke","stylers":[{"color":"#dddddd"}]},
{"featureType":"water","elementType":"geometry","stylers":[{"color":"#cfcfcf"}]},
{"featureType":"poi","stylers":[{"visibility":"off"}]},
{"featureType":"transit","stylers":[{"visibility":"off"}]}
]''';
