import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:driver_app/core/constants/app_colors.dart';

class MapWidget extends StatelessWidget {
  final LatLng? driverPosition;
  final LatLng? destination;
  final List<LatLng>? routePoints;
  final double zoom;
  final bool showControls;

  const MapWidget({super.key, this.driverPosition, this.destination, this.routePoints, this.zoom = 14.0, this.showControls = false});

  @override
  Widget build(BuildContext context) {
    final center = driverPosition ?? const LatLng(33.5731, -7.5898); // Casablanca
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: FlutterMap(
        options: MapOptions(initialCenter: center, initialZoom: zoom, interactionOptions: InteractionOptions(flags: showControls ? InteractiveFlag.all : InteractiveFlag.none)),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'ma.go212.driver'),
          if (routePoints != null && routePoints!.length >= 2)
            PolylineLayer(polylines: [
              Polyline(points: routePoints!, strokeWidth: 5, color: AppColors.info, borderStrokeWidth: 2, borderColor: AppColors.info.withOpacity(0.3)),
            ]),
          MarkerLayer(markers: [
            if (driverPosition != null)
              Marker(point: driverPosition!, width: 44, height: 44, child: Container(
                decoration: BoxDecoration(color: AppColors.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))]),
                child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 20),
              )),
            if (destination != null)
              Marker(point: destination!, width: 40, height: 40, child: Container(
                decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: [BoxShadow(color: AppColors.danger.withOpacity(0.3), blurRadius: 12)]),
                child: const Icon(Icons.place_rounded, color: Colors.white, size: 18),
              )),
          ]),
        ],
      ),
    );
  }
}

// Route simulation for Casablanca
class CasablancaRoutes {
  static const LatLng ainDiab = LatLng(33.5884, -7.6617);
  static const LatLng maarif = LatLng(33.5750, -7.6300);
  static const LatLng gareCasa = LatLng(33.5890, -7.5891);
  static const LatLng sidiMaarouf = LatLng(33.5350, -7.6350);
  static const LatLng hassanII = LatLng(33.6085, -7.6326);

  static List<LatLng> ainDiabToMaarif = [ainDiab, const LatLng(33.5860, -7.6550), const LatLng(33.5830, -7.6480), const LatLng(33.5800, -7.6400), const LatLng(33.5780, -7.6350), maarif];
  static List<LatLng> gareToSidiMaarouf = [gareCasa, const LatLng(33.5800, -7.5950), const LatLng(33.5700, -7.6050), const LatLng(33.5550, -7.6200), sidiMaarouf];
}
