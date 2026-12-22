import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/geocoding_service.dart';
import 'package:driver_app/core/services/routing_service.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/config/app_config.dart';

// ── GoEat 5-phase delivery enum ───────────────────────────────────────────────
// Gives fine-grained French labels for each step of the GoEat delivery lifecycle.
enum _GoEatPhase {
  atRestaurant, // 📍 Je suis au restaurant
  gotOrder, // 🛒 J'ai récupéré la commande
  enRoute, // 🛵 Je suis en route
  atClient, // 🏠 Je suis chez le client
  confirmed, // ✅ Commande livrée
}

extension _GoEatPhaseX on _GoEatPhase {
  String get label => switch (this) {
        _GoEatPhase.atRestaurant => 'Au restaurant',
        _GoEatPhase.gotOrder => 'Commande récupérée',
        _GoEatPhase.enRoute => 'En route',
        _GoEatPhase.atClient => 'Chez le client',
        _GoEatPhase.confirmed => 'Livré',
      };
  IconData get icon => switch (this) {
        _GoEatPhase.atRestaurant => Icons.place_rounded,
        _GoEatPhase.gotOrder => Icons.shopping_bag_rounded,
        _GoEatPhase.enRoute => Icons.delivery_dining_rounded,
        _GoEatPhase.atClient => Icons.home_rounded,
        _GoEatPhase.confirmed => Icons.check_circle_rounded,
      };
}

class MissionTrackingScreen extends StatefulWidget {
  final Mission mission;
  const MissionTrackingScreen({super.key, required this.mission});
  @override
  State<MissionTrackingScreen> createState() => _MissionTrackingScreenState();
}

class _MissionTrackingScreenState extends State<MissionTrackingScreen>
    with TickerProviderStateMixin {
  late Mission m;
  late AnimationController _pulseCtrl, _stepCtrl, _washCtrl;
  final _socket = DriverSocketService.instance;

  // GPS — null until actual GPS fix confirmed (prevents fake Casablanca position on map)
  bool _gpsReady = false;
  LatLng _driverPos =
      const LatLng(33.5731, -7.5898); // Casablanca fallback, only used once _gpsReady
  LatLng? _clientPos; // delivery destination (leg 2)
  LatLng? _pickupPos; // restaurant / pickup (leg 1, GoEat only)
  List<LatLng> _routePoints = [];
  LatLngBounds? _routeBounds; // for camera fitBounds
  String? _routeDistanceKm;
  StreamSubscription<Position>? _posSub;
  DateTime? _lastRouteFetch; // throttle route API calls
  bool _routeFetchInProgress = false; // prevent concurrent fetches

  // Wash timer (driver-set duration)
  int _washDurationSeconds = 30 * 60; // default 30 min, overridden by dialog
  int _washSecondsElapsed = 0;
  double _washProgress = 0.0;
  Timer? _washTimer;

  // ── GoEat Prep Time Countdown (vendor-set ETA) ────────────────
  int? _prepTotalSeconds;
  int _prepRemainingSeconds = 0;
  Timer? _prepTimer;
  bool get _showPrepCountdown =>
      _prepTotalSeconds != null &&
      m.service == ServiceType.goEat &&
      (_goEatPhase == _GoEatPhase.atRestaurant || _goEatPhase == _GoEatPhase.gotOrder);

  // ── GoEat 5-phase state (replaces generic 4-step for GoEat service) ─────
  _GoEatPhase _goEatPhase = _GoEatPhase.atRestaurant;

  // ── GoEat 2-leg destination helper ──────────────────────────────
  /// Phase 1–2 → restaurant (pickup), Phase 3+ → client (delivery)
  LatLng? get _activeDestination {
    if (m.service == ServiceType.goEat) {
      final atPickup =
          _goEatPhase == _GoEatPhase.atRestaurant || _goEatPhase == _GoEatPhase.gotOrder;
      if (atPickup && _pickupPos != null) return _pickupPos;
      return _clientPos;
    }
    return _clientPos;
  }

  @override
  void initState() {
    super.initState();
    m = widget.mission;
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _stepCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _washCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 1800));
    _stepCtrl.forward();

    // Pre-seed pickup and delivery GPS from mission payload
    if (m.service == ServiceType.goEat) {
      if (m.pickupLat != null && m.pickupLng != null) {
        _pickupPos = LatLng(m.pickupLat!, m.pickupLng!);
      }
      if (m.deliveryLat != null && m.deliveryLng != null) {
        _clientPos = LatLng(m.deliveryLat!, m.deliveryLng!);
      } else if (m.clientLat != null && m.clientLng != null) {
        _clientPos = LatLng(m.clientLat!, m.clientLng!);
      }
    } else {
      // GoWash / other: seed from clientLat/Lng if available
      if (m.clientLat != null && m.clientLng != null) {
        _clientPos = LatLng(m.clientLat!, m.clientLng!);
      }
    }

    // If coordinates are still missing, try geocoding from address strings
    _geocodeFallback();

    _startRealGpsAndRoute();
    _socket.connect(m.id);

    _socket.onClientLocation = (lat, lng) {
      if (!mounted) return;
      // Store in mission model so NavigationMapScreen can use them
      m.clientLat = lat;
      m.clientLng = lng;
      setState(() {
        _clientPos = LatLng(lat, lng);
      });
      if (_gpsReady) {
        // GPS ready — fetch immediately
        _fetchGoogleRoute();
      } else {
        // GPS not ready yet — the position stream will trigger fetch once GPS lands
        if (kDebugMode) {
          debugPrint('⚠️ Client GPS received before driver GPS — route deferred until GPS fix');
        }
      }
      if (kDebugMode) debugPrint('🎯 Client GPS: $lat, $lng');
    };

    // ── Listen to GoEat vendor accept event for prep time countdown ────────
    _socket.onGoEatOrderAccepted = (Map<String, dynamic> data) {
      final orderId = data['orderId'] as String?;
      // Only apply if this event is for our current mission
      if (orderId != null && orderId == m.id) {
        final prepMins = data['estimatedPrepMinutes'] as int?;
        final acceptedAtStr = data['prepAcceptedAt'] as String?;
        if (prepMins != null) {
          final acceptedAt = acceptedAtStr != null
              ? DateTime.tryParse(acceptedAtStr) ?? DateTime.now()
              : DateTime.now();
          _startPrepCountdown(prepMins, acceptedAt);
        }
      }
    };

    // Also seed from mission data if already accepted
    if (m.estimatedPrepMinutes != null && m.prepAcceptedAt != null) {
      _startPrepCountdown(m.estimatedPrepMinutes!, m.prepAcceptedAt!);
    }
  }

  void _startPrepCountdown(int prepMins, DateTime acceptedAt) {
    _prepTotalSeconds = prepMins * 60;
    final elapsed = DateTime.now().difference(acceptedAt).inSeconds;
    _prepRemainingSeconds = (_prepTotalSeconds! - elapsed).clamp(0, _prepTotalSeconds!);
    _prepTimer?.cancel();
    if (_prepRemainingSeconds <= 0) return;
    _prepTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_prepRemainingSeconds > 0) {
          _prepRemainingSeconds--;
        } else {
          _prepTimer?.cancel();
        }
      });
    });
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _stepCtrl.dispose();
    _washCtrl.dispose();
    _washTimer?.cancel();
    _prepTimer?.cancel();
    _posSub?.cancel();
    _socket.endMission();
    super.dispose();
  }

  // ── Geocode missing coordinates from address strings ──────────
  /// When Mission coordinates are null (restaurant/order lacks GPS in DB),
  /// we geocode from the address strings as a fallback.
  Future<void> _geocodeFallback() async {
    final geo = GeocodingService.instance;
    bool changed = false;

    // GoEat: geocode restaurant address (pickup) if missing
    if (m.service == ServiceType.goEat && _pickupPos == null) {
      final addr = m.pickupAddress;
      if (addr.isNotEmpty) {
        if (kDebugMode) debugPrint('📍 Geocoding pickup: "$addr"');
        final result = await geo.geocode(addr);
        if (result != null && mounted) {
          _pickupPos = result;
          m.pickupLat = result.latitude;
          m.pickupLng = result.longitude;
          changed = true;
          if (kDebugMode) debugPrint('✅ Pickup geocoded: ${result.latitude}, ${result.longitude}');
        }
      }
    }

    // GoEat: geocode delivery address (client destination) if missing
    if (m.service == ServiceType.goEat && _clientPos == null) {
      final addr = m.destinationAddress;
      if (addr.isNotEmpty) {
        if (kDebugMode) debugPrint('📍 Geocoding delivery: "$addr"');
        final result = await geo.geocode(addr);
        if (result != null && mounted) {
          _clientPos = result;
          m.deliveryLat = result.latitude;
          m.deliveryLng = result.longitude;
          m.clientLat = result.latitude;
          m.clientLng = result.longitude;
          changed = true;
          if (kDebugMode) {
            debugPrint('✅ Delivery geocoded: ${result.latitude}, ${result.longitude}');
          }
        }
      }
    }

    // GoWash / other: geocode destination address if missing
    if (m.service != ServiceType.goEat && _clientPos == null) {
      final addr = m.destinationAddress;
      if (addr.isNotEmpty && addr != 'Sur place · Casablanca') {
        if (kDebugMode) debugPrint('📍 Geocoding destination: "$addr"');
        final result = await geo.geocode(addr);
        if (result != null && mounted) {
          _clientPos = result;
          m.clientLat = result.latitude;
          m.clientLng = result.longitude;
          changed = true;
          if (kDebugMode) {
            debugPrint('✅ Destination geocoded: ${result.latitude}, ${result.longitude}');
          }
        }
      }
    }

    // If we got new coordinates and GPS is already ready, fetch route
    if (changed && mounted) {
      setState(() {});
      if (_gpsReady) {
        _lastRouteFetch = null;
        _fetchGoogleRoute();
      }
    }
  }

  // ── GPS + routing ─────────────────────────────────────────────
  Future<void> _startRealGpsAndRoute() async {
    final ok = await DriverSocketService.instance.requestLocationPermission();
    if (!ok) {
      if (kDebugMode) {
        debugPrint('❌ Location permission denied — map will not show driver position');
      }
      return;
    }
    try {
      if (kDebugMode) debugPrint('📍 Acquiring GPS fix...');
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      if (!mounted) return;

      final realPos = LatLng(pos.latitude, pos.longitude);
      if (kDebugMode) {
        debugPrint('✅ GPS fix: ${pos.latitude}, ${pos.longitude} '
            '(accuracy: ${pos.accuracy.toStringAsFixed(0)}m)');
      }

      setState(() {
        _driverPos = realPos;
        _gpsReady = true; // ← now the map will show the real driver marker
      });

      // Send initial position to server
      _socket.sendDriverLocation(m.id, pos.latitude, pos.longitude);

      // Fetch route now that we have a real origin
      if (_activeDestination != null) {
        if (kDebugMode) {
          debugPrint(
              '🗺️  Fetching route → dest: ${_activeDestination!.latitude}, ${_activeDestination!.longitude}');
        }
        _fetchGoogleRoute();
      } else {
        if (kDebugMode) debugPrint('⚠️  No active destination yet — route fetch deferred');
      }

      // Stream updates
      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen((p) {
        if (!mounted) return;
        final newPos = LatLng(p.latitude, p.longitude);
        setState(() {
          _driverPos = newPos;
          _gpsReady = true;
        });
        _socket.sendDriverLocation(m.id, p.latitude, p.longitude);
        // Throttle route fetch — only refetch every 30s or if no route yet
        if (_activeDestination != null &&
            (_routePoints.isEmpty ||
                _lastRouteFetch == null ||
                DateTime.now().difference(_lastRouteFetch!).inSeconds > 30)) {
          _lastRouteFetch = DateTime.now();
          _fetchGoogleRoute();
        }
      });
    } catch (e) {
      if (kDebugMode) debugPrint('❌ GPS error: $e');
      // Try with last-known position as fallback
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && mounted) {
          if (kDebugMode) {
            debugPrint('📍 Using last-known GPS: ${last.latitude}, ${last.longitude}');
          }
          setState(() {
            _driverPos = LatLng(last.latitude, last.longitude);
            _gpsReady = true;
          });
          _socket.sendDriverLocation(m.id, last.latitude, last.longitude);
          if (_activeDestination != null) _fetchGoogleRoute();
        }
      } catch (_) {}
    }
  }

  Future<void> _fetchGoogleRoute() async {
    // Prevent concurrent fetches
    if (_routeFetchInProgress) return;
    final dest = _activeDestination;
    if (dest == null) {
      if (kDebugMode) debugPrint('⚠️ Route skipped: no active destination');
      return;
    }
    if (!_gpsReady) {
      if (kDebugMode) debugPrint('⚠️ Route skipped: GPS not ready yet');
      return;
    }

    final latDiff = (_driverPos.latitude - dest.latitude).abs();
    final lngDiff = (_driverPos.longitude - dest.longitude).abs();
    // Reject obviously bogus coordinates (cross-continental difference)
    if (latDiff > 30 || lngDiff > 30) {
      if (kDebugMode) {
        debugPrint('⚠️ Route skipped: coords too far apart '
            '(driver: ${_driverPos.latitude},${_driverPos.longitude} '
            'dest: ${dest.latitude},${dest.longitude})');
      }
      return;
    }

    _routeFetchInProgress = true;
    if (kDebugMode) {
      debugPrint('🗺️  fetchRoute '
          'from: ${_driverPos.latitude},${_driverPos.longitude} '
          'to: ${dest.latitude},${dest.longitude}');
    }

    try {
      final result = await RoutingService.instance.fetchRouteWithSteps(_driverPos, dest);
      if (!mounted) return;
      if (!result.isEmpty) {
        setState(() {
          _routePoints = result.points;
          _routeBounds = result.bounds;
          _routeDistanceKm = result.distanceKm;
          if (result.etaMinutes > 0) m.estimatedMinutes = result.etaMinutes;
        });
        if (kDebugMode) {
          debugPrint('✅ Route painted: ${result.points.length} pts '
              '| ETA ${result.etaMinutes} min | ${result.distanceKm} km');
        }
      } else {
        if (kDebugMode) debugPrint('⚠️ Route fetch returned empty');
      }
    } finally {
      _routeFetchInProgress = false;
    }
  }

  // ── Navigation app picker ─────────────────────────────────────
  /// Shows a bottom sheet to choose between Google Maps and Waze.
  Future<void> _launchNavPicker() async {
    final dest = _activeDestination;
    if (dest == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Position de destination non disponible.'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    final lat = dest.latitude;
    final lng = dest.longitude;
    final label = m.service == ServiceType.goEat && _goEatPhase == _GoEatPhase.atRestaurant
        ? 'Restaurant'
        : 'Destination';

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // drag handle
            Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                    color: AppColors.background, borderRadius: BorderRadius.circular(2))),
            Text('Naviguer vers $label',
                style: GoogleFonts.outfit(
                    fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.text)),
            Text('${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
                style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
            const SizedBox(height: 20),
            // Google Maps
            _NavAppTile(
              color: const Color(0xFF4285F4),
              icon: Icons.map_rounded,
              label: 'Google Maps',
              subtitle: 'Navigation GPS temps réel',
              onTap: () async {
                Navigator.pop(context);
                // Format with 6 decimal precision for exact pin
                final latStr = lat.toStringAsFixed(6);
                final lngStr = lng.toStringAsFixed(6);
                // Direct Google Maps navigation deep-link
                try {
                  await launchUrl(
                    Uri.parse('google.navigation:q=$latStr,$lngStr&mode=d'),
                    mode: LaunchMode.externalApplication,
                  );
                } catch (_) {
                  // Fallback: geo URI (opens any installed maps app)
                  try {
                    await launchUrl(
                      Uri.parse('geo:$latStr,$lngStr?q=$latStr,$lngStr'),
                      mode: LaunchMode.externalApplication,
                    );
                  } catch (_) {
                    // Final fallback: browser
                    try {
                      await launchUrl(
                        Uri.parse('https://maps.google.com/maps?daddr=$latStr,$lngStr'),
                        mode: LaunchMode.externalApplication,
                      );
                    } catch (e) {
                      if (kDebugMode) debugPrint('GMaps error: $e');
                    }
                  }
                }
              },
            ),
            const SizedBox(height: 12),
            _NavAppTile(
              color: const Color(0xFF33CCFF),
              icon: Icons.directions_car_rounded,
              label: 'Waze',
              subtitle: 'Trafic en temps réel',
              onTap: () async {
                Navigator.pop(context);
                final latStr = lat.toStringAsFixed(6);
                final lngStr = lng.toStringAsFixed(6);
                // ONLY use HTTPS URL — waze:// scheme opens Waze but drops coordinates on Samsung.
                // https://waze.com/ul is a verified Android App Link that Waze intercepts
                // and correctly parses ll= coordinates from.
                final wazeUrl = 'https://waze.com/ul?ll=$latStr%2C$lngStr&navigate=yes&z=17';
                try {
                  await launchUrl(
                    Uri.parse(wazeUrl),
                    mode: LaunchMode.externalApplication,
                  );
                } catch (e) {
                  if (kDebugMode) debugPrint('Waze error: $e');
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Impossible d\'ouvrir Waze'),
                      backgroundColor: Colors.orange,
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Call client ───────────────────────────────────────────────
  Future<void> _callClient() async {
    final phone = m.clientPhone.trim();
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Numéro de téléphone non disponible'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }
    final uri = Uri.parse('tel:$phone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Appel → $phone'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Call error: $e');
    }
  }

  Future<void> _updateBookingStatus(String id, String status) async {
    try {
      const storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      // GoEat uses its own driver status endpoint
      if (m.service == ServiceType.goEat) {
        await http.patch(
          Uri.parse('${AppConfig.baseUrl}/api/goeat/driver/orders/$id/status'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer ${token ?? ""}'},
          body: jsonEncode({'status': status}),
        );
      } else {
        await http.patch(
          Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$id/status'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer ${token ?? ""}'},
          body: jsonEncode({'status': status}),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Status update error: $e');
    }
  }

  // ── Wash timer ────────────────────────────────────────────────
  void _startWashTimer() {
    _washSecondsElapsed = 0;
    _washProgress = 0.0;
    _washCtrl.duration = Duration(seconds: _washDurationSeconds);
    _washCtrl.forward(from: 0);
    _washTimer?.cancel();
    _washTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _washSecondsElapsed++;
        _washProgress = (_washSecondsElapsed / _washDurationSeconds).clamp(0.0, 1.0);
        if (_washProgress >= 1.0) t.cancel();
      });
    });
  }

  String get _washTimeLeft {
    final r = (_washDurationSeconds - _washSecondsElapsed).clamp(0, _washDurationSeconds);
    return '${(r ~/ 60).toString().padLeft(2, '0')}:${(r % 60).toString().padLeft(2, '0')}';
  }

  // ── Show duration picker before starting wash ────────────────
  Future<int?> _showDurationPicker() async {
    int selected = 30; // default minutes
    return showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
                backgroundColor: AppColors.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                title: Text('⏱️ Durée du lavage',
                    style: GoogleFonts.outfit(
                        color: AppColors.text, fontSize: 18, fontWeight: FontWeight.w800)),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Choisissez la durée estimée du lavage :',
                      style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 13)),
                  const SizedBox(height: 20),
                  Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [15, 20, 30, 45, 60]
                          .map((min) => GestureDetector(
                                onTap: () => setS(() => selected = min),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  decoration: BoxDecoration(
                                    color:
                                        selected == min ? AppColors.primary : AppColors.background,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected == min
                                          ? AppColors.primary
                                          : AppColors.background,
                                    ),
                                    boxShadow: selected == min
                                        ? [
                                            BoxShadow(
                                                color: AppColors.primary.withValues(alpha: 0.4),
                                                blurRadius: 12)
                                          ]
                                        : null,
                                  ),
                                  child: Text('$min min',
                                      style: GoogleFonts.outfit(
                                          color: selected == min
                                              ? Colors.white
                                              : AppColors.textSecondary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15)),
                                ),
                              ))
                          .toList()),
                  const SizedBox(height: 16),
                  Text('Le client verra une jauge animée en temps réel.',
                      style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 11),
                      textAlign: TextAlign.center),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, null),
                      child: Text('Annuler',
                          style: GoogleFonts.outfit(color: AppColors.textSecondary))),
                  ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, selected),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      child: Text('Commencer',
                          style: GoogleFonts.outfit(
                              color: Colors.white, fontWeight: FontWeight.w700))),
                ],
              )),
    );
  }

  // ── OTP Verification Dialog (GoEat only) ────────────────────────
  Future<bool> _showOtpDialog(String orderId) async {
    final controllers = List.generate(5, (_) => TextEditingController());
    final focuses = List.generate(5, (_) => FocusNode());
    bool popped = false;
    String? errorMsg;
    bool loading = false;
    bool locked = false;

    Future<bool?> submit(StateSetter setS, BuildContext sheetCtx) async {
      final otp = controllers.map((c) => c.text.trim()).join();
      if (otp.length != 5) return null;
      if (popped) return null;
      if (!sheetCtx.mounted) return null;
      setS(() {
        loading = true;
        errorMsg = null;
      });

      try {
        const storage = AppStorage.instance;
        final token = await storage.read(key: 'access_token');
        final res = await http
            .post(
              Uri.parse('${AppConfig.baseUrl}/api/goeat/driver/orders/$orderId/verify-otp'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ${token ?? ""}',
              },
              body: jsonEncode({'otp': otp}),
            )
            .timeout(const Duration(seconds: 10));

        Map<String, dynamic> body;
        try {
          final decoded = jsonDecode(res.body);
          body = decoded is Map<String, dynamic> ? decoded : {};
        } catch (_) {
          if (!popped && sheetCtx.mounted) {
            setS(() {
              loading = false;
              errorMsg = 'Réponse invalide du serveur';
            });
          }
          return false;
        }

        if (res.statusCode == 200 && body['verified'] == true) {
          return true;
        }

        final code = body['code']?.toString() ?? '';
        if (!popped && sheetCtx.mounted) {
          if (code == 'OTP_LOCKED' || res.statusCode == 429) {
            setS(() {
              locked = true;
              loading = false;
              errorMsg = 'Commande verrouillée — contactez l\'admin';
            });
          } else {
            final raw = body['message'];
            setS(() {
              loading = false;
              errorMsg = raw is String ? raw : 'Code incorrect';
            });
          }
        }
        return false;
      } catch (e) {
        if (!popped && sheetCtx.mounted) {
          setS(() {
            loading = false;
            errorMsg = 'Erreur réseau — réessayez';
          });
        }
        return false;
      }
    }

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setS) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                          color: AppColors.textSecondary, borderRadius: BorderRadius.circular(2))),
                  Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [AppColors.primary, AppColors.primary])),
                      child: const Icon(Icons.shield_rounded, color: Colors.white, size: 24)),
                  const SizedBox(height: 14),
                  Text('Code de sécurité',
                      style: GoogleFonts.outfit(
                          fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
                  const SizedBox(height: 4),
                  Text('Demandez le code 5 chiffres au client',
                      style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                  const SizedBox(height: 20),
                  Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                          5,
                          (i) => Container(
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                width: ((MediaQuery.sizeOf(sheetCtx).width - 78) / 5)
                                    .clamp(28.0, 52.0),
                                height: 60,
                                decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: errorMsg != null
                                            ? AppColors.error.withValues(alpha: 0.7)
                                            : AppColors.primary.withValues(alpha: 0.4),
                                        width: 1.5)),
                                child: TextFormField(
                                  controller: controllers[i],
                                  focusNode: focuses[i],
                                  enabled: !loading && !locked,
                                  keyboardType: TextInputType.number,
                                  maxLength: 1,
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.outfit(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.primary),
                                  decoration: const InputDecoration(
                                      border: InputBorder.none,
                                      counterText: '',
                                      contentPadding: EdgeInsets.zero),
                                  onChanged: (v) {
                                    if (v.isNotEmpty && i < 4) {
                                      focuses[i + 1].requestFocus();
                                    } else if (v.isEmpty && i > 0) {
                                      focuses[i - 1].requestFocus();
                                    }
                                    if (controllers.every((c) => c.text.isNotEmpty)) {
                                      submit(setS, sheetCtx).then((ok) {
                                        if (ok == true && !popped && sheetCtx.mounted) {
                                          popped = true;
                                          Navigator.pop(sheetCtx, true);
                                        }
                                      });
                                    }
                                  },
                                ),
                              ))),
                  if (errorMsg != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                          color: locked
                              ? AppColors.error.withValues(alpha: 0.3)
                              : AppColors.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: locked
                                  ? AppColors.error.withValues(alpha: 0.5)
                                  : AppColors.error.withValues(alpha: 0.25))),
                      child: Row(children: [
                        Icon(locked ? Icons.lock_rounded : Icons.error_outline_rounded,
                            size: 14, color: AppColors.error),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(errorMsg!,
                                style: GoogleFonts.inter(
                                    fontSize: 11, color: AppColors.error, height: 1.4)))
                      ]),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (loading)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: CircularProgressIndicator(color: AppColors.primary))
                  else if (!locked) ...[
                    SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16))),
                            onPressed: () async {
                              final ok = await submit(setS, sheetCtx);
                              if (ok == true && !popped && sheetCtx.mounted) {
                                popped = true;
                                Navigator.pop(sheetCtx, true);
                              }
                            },
                            child: Text('Confirmer la livraison',
                                style: GoogleFonts.outfit(
                                    fontSize: 15, fontWeight: FontWeight.w800)))),
                    const SizedBox(height: 8),
                    TextButton(
                        onPressed: () {
                          if (!popped && sheetCtx.mounted) {
                            popped = true;
                            Navigator.pop(sheetCtx, false);
                          }
                        },
                        child: Text('Annuler',
                            style: GoogleFonts.inter(color: AppColors.textSecondary))),
                  ] else
                    TextButton(
                        onPressed: () {
                          if (!popped && sheetCtx.mounted) {
                            popped = true;
                            Navigator.pop(sheetCtx, false);
                          }
                        },
                        child: Text('Fermer',
                            style: GoogleFonts.inter(color: AppColors.textSecondary))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );

    for (final c in controllers) {
      c.dispose();
    }
    for (final f in focuses) {
      f.dispose();
    }
    return result ?? false;
  }

  // ── Step advancement ──────────────────────────────────────────
  void _advance() async {
    // ── GoEat 5-phase advance ──────────────────────────────────────────
    if (m.service == ServiceType.goEat) {
      // Phase 4: at client — require OTP before confirming delivery
      if (_goEatPhase == _GoEatPhase.atClient) {
        final verified = await _showOtpDialog(m.id);
        if (!verified) return;
        _stepCtrl.reverse().then((_) {
          setState(() {
            _goEatPhase = _GoEatPhase.confirmed;
            m.currentStep = DeliveryStep.delivered;
            m.status = MissionStatus.completed;
          });
          _socket.sendStatus(m.id, 'done');
          _socket.endMission();
          _stepCtrl.forward();
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Row(children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white),
              const SizedBox(width: 10),
              Text('Livraison GoEat confirmée ! +${m.price.toStringAsFixed(0)} DH 🎉',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w600, color: Colors.white)),
            ]),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ));
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) Navigator.pop(context);
          });
        });
        return;
      }

      // Phases 1–3 — step forward
      _stepCtrl.reverse().then((_) {
        setState(() {
          switch (_goEatPhase) {
            case _GoEatPhase.atRestaurant:
              // “J’y suis” — driver arrived at restaurant
              _goEatPhase = _GoEatPhase.gotOrder;
              m.currentStep = DeliveryStep.enRoute; // intermediate
              _socket.sendStatus(m.id, 'accepted');
              _updateBookingStatus(m.id, 'accepted');
              break;

            case _GoEatPhase.gotOrder:
              // “Récupéré” — picked up order, switching to leg 2
              _goEatPhase = _GoEatPhase.enRoute;
              m.currentStep = DeliveryStep.enRoute;
              m.enRouteAt = DateTime.now();
              _socket
                  .sendStatusWithData(m.id, 'en_route', {'estimatedMinutes': m.estimatedMinutes});
              _updateBookingStatus(m.id, 'delivering');
              // Switch map leg to client destination
              _routePoints = [];
              _routeDistanceKm = null;
              _routeBounds = null;
              _lastRouteFetch = null;
              _routeFetchInProgress = false;
              _fetchGoogleRoute();
              break;

            case _GoEatPhase.enRoute:
              // “Je suis arrivé” — driver at client
              _goEatPhase = _GoEatPhase.atClient;
              m.currentStep = DeliveryStep.arrived;
              _socket.sendStatus(m.id, 'arrived');
              _updateBookingStatus(m.id, 'arrived');
              break;

            case _GoEatPhase.atClient:
            case _GoEatPhase.confirmed:
              break; // handled above or done
          }
        });
        _stepCtrl.forward();
      });
      return;
    }

    // ── GoWash / default flow ─────────────────────────────────────
    if (m.currentStep == DeliveryStep.arrived) {
      // Show duration picker before starting wash
      final minutes = await _showDurationPicker();
      if (minutes == null) return; // user cancelled
      _washDurationSeconds = minutes * 60;
      // Emit washing with duration so customer timer syncs
      _socket.sendStatusWithData(m.id, 'washing', {'estimatedSeconds': _washDurationSeconds});
      _updateBookingStatus(m.id, 'washing');
      _stepCtrl.reverse().then((_) {
        setState(() {
          m.currentStep = DeliveryStep.delivered;
          m.estimatedMinutes = minutes;
          m.status = MissionStatus.active;
        });
        _stepCtrl.forward();
        _startWashTimer();
      });
      return;
    }

    _stepCtrl.reverse().then((_) {
      setState(() {
        switch (m.currentStep) {
          case DeliveryStep.accepted:
            m.currentStep = DeliveryStep.enRoute;
            m.enRouteAt = DateTime.now();
            m.estimatedMinutes = 14;
            // Send estimatedMinutes so customer ETA chip shows real time
            _socket.sendStatusWithData(m.id, 'enroute', {'estimatedMinutes': m.estimatedMinutes});
            _updateBookingStatus(m.id, 'enroute');
            break;
          case DeliveryStep.enRoute:
            m.currentStep = DeliveryStep.arrived;
            m.estimatedMinutes = 0;
            _socket.sendStatus(m.id, 'surplace');
            _updateBookingStatus(m.id, 'surplace');
            break;
          case DeliveryStep.arrived:
            break; // handled above
          case DeliveryStep.delivered:
            // Washing complete — emit 'done' (customer listens for this)
            m.status = MissionStatus.completed;
            _socket.sendStatus(m.id, 'done');
            _updateBookingStatus(m.id, 'completed');
            _socket.endMission();
            break;
        }
      });
      _stepCtrl.forward();
      if (m.status == MissionStatus.completed) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Text('Mission terminée ! +${m.price.toStringAsFixed(0)} MAD 🎉',
                style: GoogleFonts.outfit(fontWeight: FontWeight.w600, color: Colors.white)),
          ]),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ));
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.pop(context);
        });
      }
    });
  }

  // ── GoEat phase descriptors (short, clean labels) ─────────────────

  String get _btnLabel => m.service == ServiceType.goEat
      ? switch (_goEatPhase) {
          _GoEatPhase.atRestaurant => 'J\'y suis',
          _GoEatPhase.gotOrder => 'Commande récupérée',
          _GoEatPhase.enRoute => 'Je suis arrivé',
          _GoEatPhase.atClient => 'Vérifier OTP',
          _GoEatPhase.confirmed => 'Terminée',
        }
      : switch (m.currentStep) {
          DeliveryStep.accepted => 'Démarrer le trajet ',
          DeliveryStep.enRoute => 'Je suis arrivé ',
          DeliveryStep.arrived => 'Commencer le lavage ',
          DeliveryStep.delivered => _washProgress >= 1.0
              ? 'Marquer comme terminé ✓'
              : 'En cours... ${(_washProgress * 100).toInt()}%',
        };

  bool get _isWashing =>
      m.currentStep == DeliveryStep.delivered && m.status == MissionStatus.active;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: DriverSheet(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                  child: Text(
                      m.service == ServiceType.goEat
                          ? _goEatPhase.label
                          : (_isWashing ? 'Lavage en cours' : m.currentStep.label),
                      style: const TextStyle(
                          color: AppColors.primaryDark, fontWeight: FontWeight.w600))),
              Text(dh(m.price), style: Theme.of(context).textTheme.titleLarge)
            ]),
            if (m.status != MissionStatus.completed) ...[
              const SizedBox(height: 10),
              PrimaryButton(
                  icon: m.service == ServiceType.goEat ? _goEatPhase.icon : Icons.arrow_forward,
                  label: _btnLabel,
                  onPressed: _advance)
            ] else
              const Pill('Mission terminée')
          ]))),
      body: ListView(padding: EdgeInsets.zero, children: [
        SizedBox(
          height: (MediaQuery.sizeOf(context).height * .39).clamp(244.0, 440.0),
          child: Stack(children: [
            Positioned.fill(
                child: MapWidget(
              // Only pass real GPS — prevents map jumping to Casablanca placeholder
              driverPosition: _gpsReady ? _driverPos : null,
              destination: _activeDestination,
              routePoints: _routePoints,
              routeBounds: _routeBounds,
              zoom: 15.0,
              showControls: true,
            )),

            // Back
            Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12)
                            ]),
                        child: const Icon(Icons.arrow_back_rounded,
                            size: 20, color: AppColors.text)))),

            Positioned(
                top: MediaQuery.paddingOf(context).top + 10,
                right: 16,
                child: Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    child: Pill(_gpsReady ? 'GPS actif' : 'Recherche GPS',
                        tint: _gpsReady ? AppColors.primaryDark : AppColors.textSecondary))),
            if (_isWashing)
              Positioned(bottom: 14, left: 16, right: 16, child: _buildWashTimerBanner())
            else
              Positioned(
                  bottom: 14,
                  left: 14,
                  right: 14,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: Panel(
                                Wrap(
                                    spacing: 10,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      const Icon(Icons.route_outlined,
                                          color: AppColors.primary, size: 18),
                                      if (m.estimatedMinutes > 0) Text('${m.estimatedMinutes} min'),
                                      if (_routeDistanceKm != null || m.distance > 0)
                                        Text('${_routeDistanceKm ?? m.distance} km'),
                                    ]),
                                inset: 12))),
                    const SizedBox(width: 8),
                    IconButton.filled(
                        tooltip: 'Naviguer avec Google Maps ou Waze',
                        style: IconButton.styleFrom(minimumSize: const Size.square(50)),
                        onPressed: _launchNavPicker,
                        icon: const Icon(Icons.navigation_rounded))
                  ])),
          ]),
        ),

        // ── Step Progress ──────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: MissionTimeline(
              steps: m.service == ServiceType.goEat
                  ? const ['Retrait', 'Collecte', 'En route', 'Client', 'Livrée']
                  : ['Accepté', 'En route', 'Sur place', _isWashing ? 'Lavage' : 'Terminé'],
              current:
                  m.service == ServiceType.goEat ? _goEatPhase.index : m.currentStep.stepIndex),
        ),
        if (_showPrepCountdown && _prepTotalSeconds! > 0)
          _PrepTimeCard(
              remainingSeconds: _prepRemainingSeconds,
              totalSeconds: _prepTotalSeconds!,
              pulse: _pulseCtrl),

        // ── Bottom card ────────────────────────────────────────
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                    color: AppColors.text.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 4))
              ]),
          child: FadeTransition(
              opacity: _stepCtrl,
              child: Column(children: [
                // Client info
                Row(children: [
                  Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              colors: [m.service.color, m.service.color.withValues(alpha: 0.7)]),
                          borderRadius: BorderRadius.circular(16)),
                      child: Center(
                          child: Text(
                              m.clientName
                                  .split(' ')
                                  .map((w) => w.isNotEmpty ? w[0] : '')
                                  .take(2)
                                  .join(),
                              style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18)))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.clientName,
                        style: GoogleFonts.outfit(
                            fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
                    Text(m.service.label,
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  ])),
                  GestureDetector(
                      onTap: _callClient,
                      child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.primary, AppColors.primary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                  color: AppColors.primary.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3))
                            ],
                          ),
                          child: const Icon(Icons.phone_rounded, color: Colors.white, size: 20))),
                  const SizedBox(width: 8),
                ]),

                const SizedBox(height: 14),
                const Divider(color: AppColors.divider, height: 1),
                const SizedBox(height: 14),

                // Wash progress card OR route info
                if (_isWashing) ...[
                  _buildWashProgressCard(),
                  const SizedBox(height: 14),
                ] else if (m.service == ServiceType.goEat &&
                    m.currentStep == DeliveryStep.accepted) ...[
                  // GoEat leg 1: heading to restaurant
                  const _TrackRow(Icons.my_location_rounded, AppColors.primary, 'VOTRE POSITION',
                      'En déplacement vers le restaurant'),
                  Padding(
                      padding: const EdgeInsets.only(left: 9),
                      child: Container(
                          width: 1.5,
                          height: 14,
                          decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                            AppColors.primary.withValues(alpha: 0.6),
                            AppColors.primary.withValues(alpha: 0.6)
                          ], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                  _TrackRow(
                      Icons.restaurant_rounded, AppColors.primary, 'RESTAURANT ', m.pickupAddress),
                  Padding(
                      padding: const EdgeInsets.only(left: 9),
                      child: Container(
                          width: 1.5,
                          height: 14,
                          decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                            AppColors.primary.withValues(alpha: 0.4),
                            AppColors.danger.withValues(alpha: 0.4)
                          ], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                  _TrackRow(Icons.location_on_rounded, AppColors.primaryDark, 'LIVRAISON CLIENT',
                      m.destinationAddress),
                  const SizedBox(height: 14),
                ] else ...[
                  _TrackRow(Icons.radio_button_checked_rounded, AppColors.primary, 'DÉPART',
                      m.pickupAddress),
                  Padding(
                      padding: const EdgeInsets.only(left: 9),
                      child: Container(
                          width: 1.5,
                          height: 14,
                          decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                            AppColors.primary.withValues(alpha: 0.6),
                            AppColors.danger.withValues(alpha: 0.6)
                          ], begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                  _TrackRow(Icons.location_on_rounded, AppColors.primaryDark, 'DESTINATION',
                      m.destinationAddress),
                  const SizedBox(height: 14),
                ],
              ])),
        ),
      ]),
    );
  }

  // Wash timer banner overlay on map
  Widget _buildWashTimerBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 16)],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(' Lavage en cours',
              style: GoogleFonts.outfit(
                  fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
          Text(_washTimeLeft,
              style: GoogleFonts.outfit(
                  fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _washProgress,
              minHeight: 8,
              backgroundColor: AppColors.textSecondary,
              valueColor: AlwaysStoppedAnimation<Color>(
                  Color.lerp(AppColors.primary, AppColors.primary, _washProgress)!),
            )),
        const SizedBox(height: 4),
        Text('${(_washProgress * 100).toStringAsFixed(0)}% terminé',
            style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
      ]),
    );
  }

  // Wash progress card in bottom panel
  Widget _buildWashProgressCard() {
    final totalMin = _washDurationSeconds ~/ 60;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [AppColors.surface, AppColors.surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.2), blurRadius: 12)],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Lavage en cours ',
                style: GoogleFonts.outfit(
                    fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text('Durée: $totalMin min · ${m.clientName}',
                style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_washTimeLeft,
                style: GoogleFonts.outfit(
                    fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary)),
            Text('restant', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
          ]),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: _washProgress,
              minHeight: 12,
              backgroundColor: AppColors.textSecondary,
              valueColor: AlwaysStoppedAnimation<Color>(
                  Color.lerp(AppColors.primary, AppColors.primary, _washProgress)!),
            )),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('0', style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
          Text('${(_washProgress * 100).toStringAsFixed(0)}%',
              style: GoogleFonts.outfit(
                  fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
          Text('$totalMin min',
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textSecondary)),
        ]),
      ]),
    );
  }
}

// ── Horizontal step progress ────────────────────────────────────

class MissionTimeline extends StatelessWidget {
  const MissionTimeline({super.key, required this.steps, required this.current});
  final List<String> steps;
  final int current;
  @override
  Widget build(BuildContext context) => Panel(
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final entry in steps.asMap().entries)
          Expanded(
              child: Semantics(
                  selected: entry.key == current,
                  label: 'Étape ${entry.key + 1} sur ${steps.length}',
                  child: Column(children: [
                    Row(children: [
                      Expanded(
                          child: Divider(
                              color: entry.key == 0
                                  ? Colors.transparent
                                  : entry.key <= current
                                      ? AppColors.primary
                                      : AppColors.border,
                              thickness: 2)),
                      AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                              color:
                                  entry.key <= current ? AppColors.primary : AppColors.background,
                              shape: BoxShape.circle),
                          child: Icon(entry.key < current ? Icons.check : Icons.circle,
                              size: entry.key < current ? 16 : 8,
                              color:
                                  entry.key <= current ? Colors.white : AppColors.textSecondary)),
                      Expanded(
                          child: Divider(
                              color: entry.key == steps.length - 1
                                  ? Colors.transparent
                                  : entry.key < current
                                      ? AppColors.primary
                                      : AppColors.border,
                              thickness: 2)),
                    ]),
                    const SizedBox(height: 6),
                    Text(entry.value,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: entry.key == current
                                ? AppColors.primaryDark
                                : AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: entry.key == current ? FontWeight.bold : FontWeight.w500))
                  ])))
      ]),
      inset: 10);
}

class _TrackRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label, address;
  const _TrackRow(this.icon, this.color, this.label, this.address);
  @override
  Widget build(BuildContext context) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: GoogleFonts.inter(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textHint,
                  letterSpacing: 0.5)),
          Text(address,
              style: GoogleFonts.outfit(
                  fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
        ])),
      ]);
}

// ── Navigation app picker tile ──────────────────────────────────
class _NavAppTile extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  const _NavAppTile({
    required this.color,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.25), width: 1.2),
          ),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: GoogleFonts.outfit(
                      fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
            ])),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textSecondary),
          ]),
        ),
      );
}

// ── GoEat Prep Time ETA Card ─────────────────────────────────────────────────
// Shows in driver app when order is confirmed/preparing with a live countdown.
class _PrepTimeCard extends StatelessWidget {
  final int remainingSeconds;
  final int totalSeconds;
  final AnimationController pulse;

  const _PrepTimeCard({
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.pulse,
  });

  String get _timeText {
    final m = remainingSeconds ~/ 60;
    final s = remainingSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  double get _progress => totalSeconds > 0 ? remainingSeconds / totalSeconds : 0.0;

  @override
  Widget build(BuildContext context) {
    final isUrgent = remainingSeconds < 120 && remainingSeconds > 0;
    final isDone = remainingSeconds <= 0;
    final cardColor = isDone
        ? AppColors.primary
        : isUrgent
            ? Colors.orange
            : AppColors.primary;

    return AnimatedBuilder(
      animation: pulse,
      builder: (_, __) => Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.softGreen,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.overlay.withValues(alpha: .04),
              blurRadius: isUrgent ? 20 : 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: cardColor.withValues(alpha: isUrgent ? 0.6 : 0.2),
            width: 1.2,
          ),
        ),
        child: Row(children: [
          // Ring indicator
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(alignment: Alignment.center, children: [
              // Background circle
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.textSecondary,
                ),
              ),
              // Progress arc
              CustomPaint(
                size: const Size(56, 56),
                painter: _MiniRingPainter(
                  progress: _progress,
                  color: isDone ? AppColors.text : cardColor,
                ),
              ),
              // Icon
              Icon(
                isDone ? Icons.check_rounded : Icons.restaurant_rounded,
                color: isDone ? AppColors.text : cardColor,
                size: 20,
              ),
            ]),
          ),
          const SizedBox(width: 16),
          // Text
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              isDone ? 'Prêt à récupérer !' : '🍳 Préparation en cours',
              style: GoogleFonts.outfit(
                color: AppColors.text,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              isDone ? 'La commande est prête' : 'Prêt dans',
              style: GoogleFonts.outfit(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ])),
          // Countdown time
          if (!isDone)
            Column(children: [
              Text(
                _timeText,
                style: GoogleFonts.outfit(
                  color: isUrgent
                      ? Color.lerp(AppColors.primaryDark, AppColors.primary, pulse.value * 0.5)
                      : AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                  letterSpacing: 1.5,
                ),
              ),
              Text(
                'restant',
                style: GoogleFonts.outfit(
                  color: AppColors.textSecondary,
                  fontSize: 10,
                ),
              ),
            ]),
          if (isDone)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.textSecondary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'GO !',
                style: GoogleFonts.outfit(
                  color: AppColors.text,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _MiniRingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _MiniRingPainter({required this.progress, required this.color});

  static const _pi = 3.141592653589793;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    const strokeWidth = 4.0;

    // Background track
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    // Progress arc (full circle → drains as time passes)
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -_pi / 2,
        2 * _pi * progress,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniRingPainter old) => old.progress != progress || old.color != color;
}
