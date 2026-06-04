import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/routing_service.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/features/chat/chat_screen.dart';
import 'package:driver_app/features/missions/navigation_map_screen.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/config/app_config.dart';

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

  // GPS — Casablanca default until actual GPS fix
  static const _casablanca = LatLng(33.5731, -7.5898);
  LatLng _driverPos = _casablanca;
  LatLng? _clientPos;
  bool _clientPosReceived = false;
  List<LatLng> _routePoints = [];
  StreamSubscription<Position>? _posSub;
  DateTime? _lastRouteFetch; // throttle route API calls

  // Wash timer (driver-set duration)
  int _washDurationSeconds = 30 * 60; // default 30 min, overridden by dialog
  int _washSecondsElapsed = 0;
  double _washProgress = 0.0;
  Timer? _washTimer;

  @override
  void initState() {
    super.initState();
    m = widget.mission;
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _stepCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _washCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 1800));
    _stepCtrl.forward();

    _startRealGpsAndRoute();
    _socket.connect(m.id);

    _socket.onClientLocation = (lat, lng) {
      if (!mounted) return;
      // Store in mission model so NavigationMapScreen can use them
      m.clientLat = lat;
      m.clientLng = lng;
      setState(() {
        _clientPos = LatLng(lat, lng);
        _clientPosReceived = true;
      });
      _fetchGoogleRoute();
      if (kDebugMode) debugPrint('🎯 Client GPS: $lat, $lng');
    };
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _stepCtrl.dispose();
    _washCtrl.dispose();
    _washTimer?.cancel();
    _posSub?.cancel();
    _socket.endMission();
    super.dispose();
  }

  // ── GPS + routing ─────────────────────────────────────────────
  Future<void> _startRealGpsAndRoute() async {
    final ok = await DriverSocketService.instance.requestLocationPermission();
    if (!ok) return;
    try {
      final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      if (!mounted) return;
      setState(() => _driverPos = LatLng(pos.latitude, pos.longitude));
      // Send initial position immediately
      _socket.sendDriverLocation(m.id, pos.latitude, pos.longitude);
      if (_clientPosReceived) _fetchGoogleRoute();

      _posSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3),
      ).listen((p) {
        if (!mounted) return;
        setState(() => _driverPos = LatLng(p.latitude, p.longitude));
        _socket.sendDriverLocation(m.id, p.latitude, p.longitude);
        // Throttle route fetch — only refetch every 30s or if no route yet
        if (_clientPosReceived && (_routePoints.isEmpty || _lastRouteFetch == null ||
            DateTime.now().difference(_lastRouteFetch!).inSeconds > 30)) {
          _lastRouteFetch = DateTime.now();
          _fetchGoogleRoute();
        }
      });
    } catch (e) {
      if (kDebugMode) debugPrint('GPS error: $e');
    }
  }

  Future<void> _fetchGoogleRoute() async {
    if (!_clientPosReceived || _clientPos == null) return;
    final latDiff = (_driverPos.latitude - _clientPos!.latitude).abs();
    final lngDiff = (_driverPos.longitude - _clientPos!.longitude).abs();
    if (latDiff > 30 || lngDiff > 30) return;
    final route = await RoutingService.instance.fetchRoute(_driverPos, _clientPos!);
    if (mounted && route.isNotEmpty) setState(() => _routePoints = route);
  }

  Future<void> _updateBookingStatus(String id, String status) async {
    try {
      const storage = FlutterSecureStorage();
      final token = await storage.read(key: 'access_token');
      await http.patch(
        Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/booking/$id/status'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer ${token ?? ""}'},
        body: jsonEncode({'status': status}),
      );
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
      if (!mounted) { t.cancel(); return; }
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
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => AlertDialog(
        backgroundColor: const Color(0xFF1E1B4B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('⏱️ Durée du lavage',
          style: GoogleFonts.outfit(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Choisissez la durée estimée du lavage :',
            style: GoogleFonts.inter(color: Colors.white.withOpacity(0.7), fontSize: 13)),
          const SizedBox(height: 20),
          Wrap(spacing: 10, runSpacing: 10, children: [15, 20, 30, 45, 60].map((min) =>
            GestureDetector(
              onTap: () => setS(() => selected = min),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: selected == min
                      ? const Color(0xFF7C3AED)
                      : Colors.white.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected == min
                        ? const Color(0xFFA78BFA)
                        : Colors.white.withOpacity(0.1),
                  ),
                  boxShadow: selected == min ? [
                    BoxShadow(color: const Color(0xFF7C3AED).withOpacity(0.4), blurRadius: 12)
                  ] : null,
                ),
                child: Text('$min min',
                  style: GoogleFonts.outfit(
                    color: selected == min ? Colors.white : Colors.white.withOpacity(0.6),
                    fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            )
          ).toList()),
          const SizedBox(height: 16),
          Text('Le client verra une jauge animée en temps réel.',
            style: GoogleFonts.inter(
              color: Colors.white.withOpacity(0.4), fontSize: 11),
            textAlign: TextAlign.center),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text('Annuler', style: GoogleFonts.outfit(color: Colors.white.withOpacity(0.4)))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, selected),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: Text('Commencer', style: GoogleFonts.outfit(
                color: Colors.white, fontWeight: FontWeight.w700))),
        ],
      )),
    );
  }

  // ── Step advancement ──────────────────────────────────────────
  void _advance() async {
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

  String get _btnLabel => switch (m.currentStep) {
    DeliveryStep.accepted  => 'Démarrer le trajet 🚗',
    DeliveryStep.enRoute   => 'Je suis arrivé sur place ✅',
    DeliveryStep.arrived   => 'Commencer le lavage 🧹',
    DeliveryStep.delivered => _washProgress >= 1.0
        ? 'Marquer comme terminé ✓'
        : 'En cours... ${(_washProgress * 100).toInt()}%',
  };

  Color get _btnColor => switch (m.currentStep) {
    DeliveryStep.accepted  => AppColors.primary,
    DeliveryStep.enRoute   => AppColors.info,
    DeliveryStep.arrived   => const Color(0xFF7C3AED),
    DeliveryStep.delivered => _washProgress >= 1.0 ? AppColors.success : AppColors.success.withOpacity(0.6),
  };

  bool get _isWashing =>
      m.currentStep == DeliveryStep.delivered && m.status == MissionStatus.active;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(children: [
        // ── Map (top 42%) ────────────────────────────────────────
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.42,
          child: Stack(children: [
            Positioned.fill(child: MapWidget(
              driverPosition: _driverPos,
              destination: _clientPos,
              routePoints: _routePoints.isNotEmpty
                  ? _routePoints
                  : (_clientPos != null ? [_driverPos, _clientPos!] : [_driverPos]),
              zoom: 14.2,
              showControls: true,
            )),

            // Back
            Positioned(top: MediaQuery.of(context).padding.top + 10, left: 16,
              child: GestureDetector(onTap: () => Navigator.pop(context),
                child: Container(width: 44, height: 44,
                  decoration: BoxDecoration(color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 12)]),
                  child: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.text)))),

            // Live badge
            Positioned(top: MediaQuery.of(context).padding.top + 10, right: 16,
              child: AnimatedBuilder(animation: _pulseCtrl, builder: (_, __) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  gradient: _isWashing
                      ? const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF5B21B6)])
                      : AppColors.gradientPrimary,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(
                    color: (_isWashing ? const Color(0xFF7C3AED) : AppColors.primary)
                        .withOpacity(0.3 + 0.2 * _pulseCtrl.value),
                    blurRadius: 12)],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text(_isWashing ? 'Lavage en cours' : 'En direct',
                    style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                ]),
              ))),

            // ETA chip
            if (m.estimatedMinutes > 0 && !_isWashing)
              Positioned(bottom: 14, left: 0, right: 0, child: Center(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 14)]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.schedule_rounded, size: 16, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text('${m.estimatedMinutes} min',
                    style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700)),
                  Container(width: 1, height: 16, margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: AppColors.divider),
                  const Icon(Icons.straighten_rounded, size: 16, color: AppColors.textHint),
                  const SizedBox(width: 6),
                  Text('${m.distance} km',
                    style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700)),
                ]),
              ))),

            // Wash timer overlay on map
            if (_isWashing)
              Positioned(bottom: 14, left: 16, right: 16, child: _buildWashTimerBanner()),

            // Navigation / Waze
            if (!_isWashing)
              Positioned(bottom: 14, right: 14, child: GestureDetector(
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => NavigationMapScreen(
                      mission: m,
                      driverPos: _driverPos,
                      clientPos: _clientPos,
                    ))),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 10)]),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.navigation_rounded, color: Color(0xFF00FF66), size: 18),
                    const SizedBox(width: 6),
                    Text('Waze', style: GoogleFonts.outfit(fontWeight: FontWeight.w700,
                        fontSize: 13, color: Colors.white)),
                  ]),
                ),
              )),
          ]),
        ),

        // ── Step Progress ──────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: _HorizontalSteps(currentStep: m.currentStep, isWashing: _isWashing),
        ),

        // ── Bottom card ────────────────────────────────────────
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04),
                  blurRadius: 16, offset: const Offset(0, 4))]),
            child: FadeTransition(
              opacity: _stepCtrl,
              child: Column(children: [
                // Client info
                Row(children: [
                  Container(width: 50, height: 50,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: [m.service.color, m.service.color.withOpacity(0.7)]),
                      borderRadius: BorderRadius.circular(16)),
                    child: Center(child: Text(
                      m.clientName.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join(),
                      style: GoogleFonts.outfit(color: Colors.white,
                          fontWeight: FontWeight.w800, fontSize: 18)))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.clientName, style: GoogleFonts.outfit(fontSize: 17,
                        fontWeight: FontWeight.w700, color: AppColors.text)),
                    Row(children: [
                      const Icon(Icons.star_rounded, size: 13, color: AppColors.gold),
                      Text(' 4.9 · ${m.service.label}',
                        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                    ]),
                  ])),
                  GestureDetector(
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('Appel → ${m.clientPhone}'),
                      backgroundColor: AppColors.primary, behavior: SnackBarBehavior.floating)),
                    child: Container(width: 40, height: 40,
                      decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.phone_rounded, color: AppColors.primary, size: 18))),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => ChatScreen(mission: m))),
                    child: Container(width: 40, height: 40,
                      decoration: BoxDecoration(color: AppColors.info.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.chat_bubble_rounded, color: AppColors.info, size: 18))),
                ]),

                const SizedBox(height: 14),
                const Divider(color: AppColors.divider, height: 1),
                const SizedBox(height: 14),

                // Wash progress card OR route info
                if (_isWashing) ...[
                  _buildWashProgressCard(),
                  const SizedBox(height: 14),
                ] else ...[
                  _TrackRow(Icons.radio_button_checked_rounded, AppColors.primary,
                      'DÉPART', m.pickupAddress),
                  Padding(padding: const EdgeInsets.only(left: 9),
                    child: Container(width: 1.5, height: 14,
                      decoration: BoxDecoration(gradient: LinearGradient(
                        colors: [AppColors.primary.withOpacity(0.6), AppColors.danger.withOpacity(0.6)],
                        begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
                  _TrackRow(Icons.location_on_rounded, AppColors.danger,
                      'DESTINATION', m.destinationAddress),
                  const SizedBox(height: 14),
                ],

                const Spacer(),

                // Price + action button
                Row(children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('GAIN', style: GoogleFonts.inter(fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textHint, letterSpacing: 0.5)),
                    Text('${m.price.toStringAsFixed(0)} MAD',
                      style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.w900,
                          color: AppColors.primary)),
                  ]),
                  const SizedBox(width: 16),
                  Expanded(
                    child: m.status != MissionStatus.completed
                        ? SizedBox(height: 52, child: ElevatedButton(
                            onPressed: _advance,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _btnColor,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              elevation: 4, shadowColor: _btnColor.withOpacity(0.4)),
                            child: Text(_btnLabel, style: GoogleFonts.outfit(
                                fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))))
                        : Container(
                            height: 52, padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                  colors: [AppColors.success, Color(0xFF16A34A)]),
                              borderRadius: BorderRadius.circular(16)),
                            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                              Text('Terminée ✓', style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white)),
                            ])),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  // Wash timer banner overlay on map
  Widget _buildWashTimerBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1B4B).withOpacity(0.95),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(
            color: const Color(0xFF7C3AED).withOpacity(0.3), blurRadius: 16)],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('🧹 Lavage en cours',
            style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
          Text(_washTimeLeft, style: GoogleFonts.outfit(
              fontSize: 20, fontWeight: FontWeight.w900, color: const Color(0xFFA78BFA))),
        ]),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: _washProgress, minHeight: 8,
            backgroundColor: Colors.white.withOpacity(0.1),
            valueColor: AlwaysStoppedAnimation<Color>(
                Color.lerp(const Color(0xFF7C3AED), const Color(0xFF06B6D4), _washProgress)!),
          )),
        const SizedBox(height: 4),
        Text('${(_washProgress * 100).toStringAsFixed(0)}% terminé',
          style: GoogleFonts.inter(fontSize: 11, color: Colors.white.withOpacity(0.6))),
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
            colors: [Color(0xFF1E1B4B), Color(0xFF2D1B69)],
            begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(
            color: const Color(0xFF7C3AED).withOpacity(0.2), blurRadius: 12)],
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Lavage en cours 🧹', style: GoogleFonts.outfit(
                fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
            Text('Durée: $totalMin min · ${m.clientName}', style: GoogleFonts.inter(
                fontSize: 12, color: Colors.white.withOpacity(0.6))),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_washTimeLeft, style: GoogleFonts.outfit(
                fontSize: 22, fontWeight: FontWeight.w900, color: const Color(0xFFA78BFA))),
            Text('restant', style: GoogleFonts.inter(
                fontSize: 11, color: Colors.white.withOpacity(0.5))),
          ]),
        ]),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: _washProgress, minHeight: 12,
            backgroundColor: Colors.white.withOpacity(0.08),
            valueColor: AlwaysStoppedAnimation<Color>(
                Color.lerp(const Color(0xFF7C3AED), const Color(0xFF06B6D4), _washProgress)!),
          )),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('0', style: GoogleFonts.inter(fontSize: 11, color: Colors.white.withOpacity(0.4))),
          Text('${(_washProgress * 100).toStringAsFixed(0)}%',
            style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w800,
                color: const Color(0xFFA78BFA))),
          Text('$totalMin min', style: GoogleFonts.inter(
              fontSize: 11, color: Colors.white.withOpacity(0.4))),
        ]),
      ]),
    );
  }
}

// ── Horizontal step progress ────────────────────────────────────
class _HorizontalSteps extends StatelessWidget {
  final DeliveryStep currentStep;
  final bool isWashing;
  const _HorizontalSteps({required this.currentStep, this.isWashing = false});

  @override
  Widget build(BuildContext context) {
    final labels = ['Accepté', 'En route', 'Sur place', isWashing ? 'Lavage 🧹' : 'Terminé'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04),
            blurRadius: 12, offset: const Offset(0, 4))]),
      child: Row(children: List.generate(DeliveryStep.values.length * 2 - 1, (i) {
        if (i.isOdd) {
          final stepIdx = i ~/ 2;
          final done = stepIdx < currentStep.stepIndex;
          return Expanded(child: Container(height: 2.5, decoration: BoxDecoration(
            gradient: done ? AppColors.gradientPrimary : null,
            color: done ? null : AppColors.divider,
            borderRadius: BorderRadius.circular(2))));
        }
        final step = DeliveryStep.values[i ~/ 2];
        final done = step.stepIndex < currentStep.stepIndex;
        final isCurrent = step == currentStep;
        final label = labels[i ~/ 2];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(duration: const Duration(milliseconds: 300),
            width: isCurrent ? 30 : 26, height: isCurrent ? 30 : 26,
            decoration: BoxDecoration(
              gradient: (done || isCurrent)
                  ? (isWashing && isCurrent
                      ? const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFF5B21B6)])
                      : AppColors.gradientPrimary)
                  : null,
              color: (done || isCurrent) ? null : AppColors.background,
              shape: BoxShape.circle,
              border: isCurrent ? null : Border.all(
                  color: done ? AppColors.primary : AppColors.divider, width: 2),
              boxShadow: isCurrent ? [BoxShadow(
                color: (isWashing ? const Color(0xFF7C3AED) : AppColors.primary).withOpacity(0.4),
                blurRadius: 10, spreadRadius: 1)] : null,
            ),
            child: Icon(done ? Icons.check_rounded : step.icon,
                size: isCurrent ? 15 : 13,
                color: (done || isCurrent) ? Colors.white : AppColors.textHint)),
          const SizedBox(height: 5),
          Text(label, style: GoogleFonts.inter(fontSize: 9,
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
              color: isCurrent
                  ? (isWashing ? const Color(0xFF7C3AED) : AppColors.primary)
                  : (done ? AppColors.textSecondary : AppColors.textHint))),
        ]);
      })),
    );
  }
}

class _TrackRow extends StatelessWidget {
  final IconData icon; final Color color; final String label, address;
  const _TrackRow(this.icon, this.color, this.label, this.address);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, size: 18, color: color), const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w700,
          color: AppColors.textHint, letterSpacing: 0.5)),
      Text(address, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600,
          color: AppColors.text), maxLines: 1, overflow: TextOverflow.ellipsis),
    ])),
  ]);
}
