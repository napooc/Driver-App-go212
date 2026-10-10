import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/services.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:async';
import 'package:driver_app/core/services/app_storage.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  bool _isOnline = true;
  final _sheetCtrl = DraggableScrollableController();
  // Null until real GPS arrives — prevents phantom Casablanca marker
  LatLng? _confirmedPos;
  StreamSubscription<Position>? _gpsStream;
  late AnimationController _pulseCtrl;

  // ── Driver info (from store) ─────────────────────────────────
  String get _driverName => DriverStore.instance.driverName ?? 'Chauffeur';
  String get _driverId   => DriverStore.instance.driverId ?? '';

  // ── Real mission list — populated from socket events and API ────
  double _totalEarnings = 0;

  final _socket = DriverSocketService.instance;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _startRealGps();
    _fetchActiveMissions();

    DriverStore.instance.addListener(_onStoreChanged);

    // Socket is now connected in MainShell — just wire status updates here
    _socket.onBookingStatusUpdate = (bookingId, status) {
      if (!mounted) return;
      if (status == 'completed' || status == 'cancelled') {
        DriverStore.instance.removeMission(bookingId);
      } else {
        DeliveryStep step = status == 'enroute'
            ? DeliveryStep.enRoute
            : status == 'surplace'
                ? DeliveryStep.arrived
                : status == 'washing'
                    ? DeliveryStep.delivered
                    : DeliveryStep.accepted;
        DriverStore.instance.updateMissionStatus(bookingId, MissionStatus.active, step);
      }
    };
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _fetchActiveMissions() async {
    final String baseUrl = AppConfig.baseUrl;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) return;

      final res = await http.get(
        Uri.parse('$baseUrl/api/v1/gowash/driver/bookings/active'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body)['data'] as List;
        if (data.isNotEmpty && mounted) {
          // Add them to store if needed, or show modal for pending ones
          for (var b in data) {
            if (b['status'] == 'pending' || b['status'] == 'assigning') {
              // Convert to the map format expected by modal
              _showAssignmentModal({
                'bookingId': b['id'],
                'pack_name': b['pack_name'],
                'vehicle_type': b['vehicle_type'],
                'price': b['price']
              });
            } else {
               // Restore active mission
               final newMission = Mission(
                  id: b['id'],
                  service: ServiceType.goWash,
                  clientName: b['client_name'] ?? 'Client GoWash',
                  clientPhone: b['client_phone'] ?? '+212600000000',
                  pickupAddress: 'Pack ${b['pack_name'] ?? 'Basic'}',
                  destinationAddress: 'Sur place · Casablanca',
                  scheduledTime: DateTime.parse(b['created_at']),
                  price: double.tryParse(b['price']?.toString() ?? '0') ?? 0.0,
                  distance: 2.5,
                  estimatedMinutes: 5,
                  status: MissionStatus.active,
                  currentStep: b['status'] == 'enroute' ? DeliveryStep.enRoute 
                               : b['status'] == 'surplace' ? DeliveryStep.arrived 
                               : b['status'] == 'washing' ? DeliveryStep.arrived 
                               : DeliveryStep.accepted,
                );
                DriverStore.instance.addMission(newMission);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching active missions: $e');
    }
  }

  @override
  void dispose() {
    DriverStore.instance.removeListener(_onStoreChanged);
    _pulseCtrl.dispose();
    _gpsStream?.cancel();
    super.dispose();
  }

  // ── Real GPS ─────────────────────────────────────────────────
  Future<void> _startRealGps() async {
    final ok = await DriverSocketService.instance.requestLocationPermission();
    if (!ok || !mounted) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      if (mounted) {
        setState(() => _confirmedPos = LatLng(pos.latitude, pos.longitude));
      }

      _gpsStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, distanceFilter: 5),
      ).listen((p) {
        if (mounted) {
          setState(() => _confirmedPos = LatLng(p.latitude, p.longitude));
        }
        // Broadcast live position to socket
        if (_driverId.isNotEmpty) {
          DriverSocketService.instance.sendDriverLocation(
              _driverId, p.latitude, p.longitude);
        }
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Dashboard GPS error: $e');
    }
  }

  void _showAssignmentModal(Map<String, dynamic> data) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _MissionOfferSheet(
        data: data,
        onAccept: () {
          Navigator.pop(ctx);
          _acceptMission(data);
        },
        onReject: () {
          Navigator.pop(ctx);
          _rejectMission(data);
        },
      ),
    );
  }

  Future<void> _rejectMission(Map<String, dynamic> data) async {
    final bookingId = data['bookingId'] as String?;
    if (bookingId == null) return;
    final String baseUrl = AppConfig.baseUrl;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      await http.post(
        Uri.parse('$baseUrl/api/v1/gowash/booking/$bookingId/unassign'),
        headers: {'Authorization': 'Bearer $token'},
      );
    } catch (e) {
      debugPrint('Failed to reject mission: $e');
    }
  }

  Future<void> _acceptMission(Map<String, dynamic> data) async {
    final bookingId = data['bookingId'] as String? ?? 'unknown';
    final price = double.tryParse(data['price']?.toString() ?? '0') ?? 0.0;

    // 1. Tell backend we accepted so it broadcasts status_update to customer and admin
    final String baseUrl = AppConfig.baseUrl;
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      await http.patch(
        Uri.parse('$baseUrl/api/v1/gowash/booking/$bookingId/status'),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: jsonEncode({'status': 'accepted'}),
      );
    } catch (e) {
      debugPrint('Failed to accept mission: $e');
    }

    final newMission = Mission(
      id: bookingId,
      service: ServiceType.goWash,
      clientName: 'Client GoWash',
      clientPhone: '+212600000000',
      pickupAddress: 'Pack ${data['pack_name'] ?? 'Basic'}',
      destinationAddress: 'Sur place · Casablanca',
      scheduledTime: DateTime.now(),
      price: price,
      distance: 2.5,
      estimatedMinutes: 5,
      status: MissionStatus.active,
      currentStep: DeliveryStep.accepted,
    );

    setState(() {
      _totalEarnings += price;
    });

    // Sync to global store so Missions/History tabs reflect live data
    DriverStore.instance.addMission(newMission);

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: newMission)),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final storeMissions = DriverStore.instance.missions;
    final active    = storeMissions.where((m) => m.status == MissionStatus.active).toList();
    final pending   = storeMissions.where((m) => m.status == MissionStatus.pending).toList();
    final completed = storeMissions.where((m) => m.status == MissionStatus.completed).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(children: [
          // ── Full screen Map ──────────────────────────────────────
          Positioned.fill(
            child: MapWidget(
              driverPosition: _confirmedPos,  // null until GPS confirmed
              zoom: 14.0,
              showControls: true,
            ),
          ),

          // ── Top floating header ──────────────────────────────────
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16, right: 16,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 6))],
              ),
              child: Row(children: [
                // Logo
                Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(gradient: AppColors.gradientPrimary, borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.all(3),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(AppAssets.logo, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$_driverName 👋', style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.text)),
                  AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: BoxDecoration(
                        color: _isOnline ? AppColors.success : AppColors.textHint,
                        shape: BoxShape.circle,
                        boxShadow: _isOnline ? [BoxShadow(color: AppColors.success.withOpacity(0.5 * _pulseCtrl.value + 0.2), blurRadius: 6)] : null,
                      )),
                      const SizedBox(width: 6),
                      Text(_isOnline ? 'EN LIGNE · DISPONIBLE' : 'HORS LIGNE',
                        style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5,
                          color: _isOnline ? AppColors.success : AppColors.textHint)),
                    ]),
                  ),
                ])),
                GestureDetector(
                  onTap: () => setState(() {
                    _isOnline = !_isOnline;
                    // Socket managed by MainShell — just toggle UI state
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 52, height: 30,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _isOnline ? AppColors.success : AppColors.divider,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: _isOnline ? [BoxShadow(color: AppColors.success.withOpacity(0.3), blurRadius: 8)] : null,
                    ),
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 250),
                      alignment: _isOnline ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                    ),
                  ),
                ),
              ]),
            ),
          ),

          // ── Floating Stats Row ───────────────────────────────────
          if (_isOnline) Positioned(
            top: MediaQuery.of(context).padding.top + 82,
            left: 16, right: 16,
            child: Row(children: [
              Expanded(child: _FloatStat(label: 'Gains du jour', value: '${_totalEarnings.toStringAsFixed(0)} MAD', icon: Icons.trending_up_rounded, color: AppColors.success)),
              const SizedBox(width: 8),
              Expanded(child: _FloatStat(label: 'Missions actives', value: '${active.length}', icon: Icons.assignment_rounded, color: AppColors.info)),
              const SizedBox(width: 8),
              Expanded(child: _FloatStat(label: 'Terminées', value: '${completed.length}', icon: Icons.check_circle_rounded, color: AppColors.primary)),
            ]),
          ),

          // ── Bottom DraggableSheet ────────────────────────────────
          if (_isOnline)
            DraggableScrollableSheet(
              controller: _sheetCtrl,
              initialChildSize: 0.34,
              minChildSize: 0.14,
              maxChildSize: 0.9,
              snap: true,
              snapSizes: const [0.34, 0.6, 0.9],
              builder: (context, scrollCtrl) => Container(
                decoration: const BoxDecoration(
                  color: AppColors.surfaceWarm,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
                  boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 30, offset: Offset(0, -8))],
                ),
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                  children: [
                    Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),

                    Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Mes missions', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
                        Text("En attente d'assignation", style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
                      ])),
                    ]),
                    const SizedBox(height: 16),

                    // Active missions
                    if (active.isNotEmpty) ...[
                      const _SectionLabel('EN COURS', AppColors.primary),
                      const SizedBox(height: 10),
                      ...active.map((m) => _ActiveMiniCard(
                        mission: m,
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: m)));
                          setState(() {});
                        },
                      )),
                      const SizedBox(height: 16),
                    ],

                    const _SectionLabel('DISPONIBLES', AppColors.textSecondary),
                    const SizedBox(height: 12),

                    if (pending.isEmpty && active.isEmpty)
                      _EmptyRadar()
                    else if (pending.isNotEmpty)
                      ...pending.map((m) => _ActiveMiniCard(mission: m, onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: m)));
                        setState(() {});
                      })),
                  ],
                ),
              ),
            )
          else
            _OfflineBanner(onGoOnline: () => setState(() {
              _isOnline = true;
              // Socket managed by MainShell
            })),
        ]),
      ),
    );
  }
}

// ── Floating stat card ─────────────────────────────────────────────
class _FloatStat extends StatelessWidget {
  final String label, value; final IconData icon; final Color color;
  const _FloatStat({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.surface, borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))],
    ),
    child: Row(children: [
      Container(width: 28, height: 28, decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(9)),
        child: Icon(icon, size: 14, color: color)),
      const SizedBox(width: 7),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: GoogleFonts.inter(fontSize: 8, fontWeight: FontWeight.w600, color: AppColors.textHint, letterSpacing: 0.3)),
        Text(value, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.text)),
      ])),
    ]),
  );
}

// ── Section label ──────────────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  final String text; final Color color;
  const _SectionLabel(this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(width: 3, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 8),
    Text(text, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: color, letterSpacing: 1)),
  ]);
}

// ── Active mission mini card ───────────────────────────────────────
class _ActiveMiniCard extends StatelessWidget {
  final Mission mission; final VoidCallback onTap;
  const _ActiveMiniCard({required this.mission, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [mission.service.color.withOpacity(0.08), AppColors.surface], begin: Alignment.centerLeft, end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mission.service.color.withOpacity(0.3), width: 1.5),
      ),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(gradient: LinearGradient(colors: [mission.service.color, mission.service.color.withOpacity(0.7)]), borderRadius: BorderRadius.circular(12)),
          child: Icon(mission.service.icon, color: Colors.white, size: 18)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(mission.pickupAddress, style: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.text)),
          Text('${mission.price.toStringAsFixed(0)} MAD · ${mission.currentStep.label}',
            style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: mission.service.color)),
        ])),
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Ouvrir', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
            const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.primary),
          ])),
      ]),
    ),
  );
}

// ── Empty state ────────────────────────────────────────────────────
class _EmptyRadar extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36),
    child: Column(children: [
      Container(width: 72, height: 72,
        decoration: BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.primary.withOpacity(0.2), blurRadius: 20)]),
        child: const Icon(Icons.radar_rounded, color: Colors.white, size: 32)),
      const SizedBox(height: 16),
      Text('En attente de missions...', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
      const SizedBox(height: 6),
      Text('Les nouvelles missions apparaîtront ici\nquand l\'admin vous les assigne.',
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
    ]),
  );
}

// ── Offline banner ─────────────────────────────────────────────────
class _OfflineBanner extends StatelessWidget {
  final VoidCallback onGoOnline;
  const _OfflineBanner({required this.onGoOnline});
  @override
  Widget build(BuildContext context) => Positioned(
    bottom: 24, left: 20, right: 20,
    child: Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.1), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(children: [
        Container(width: 52, height: 52,
          decoration: BoxDecoration(color: AppColors.danger.withOpacity(0.1), shape: BoxShape.circle),
          child: const Icon(Icons.wifi_off_rounded, color: AppColors.danger, size: 26)),
        const SizedBox(height: 12),
        Text('Vous êtes hors ligne', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text)),
        const SizedBox(height: 6),
        Text('Activez votre statut pour recevoir les missions GoWash.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, height: 52, child: ElevatedButton(
          onPressed: onGoOnline,
          child: Text('Aller en ligne', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
        )),
      ]),
    ),
  );
}

// ────────────────────────────────────────────────────────────────
// WORLD-CLASS MISSION OFFER SHEET
// ────────────────────────────────────────────────────────────────
class _MissionOfferSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _MissionOfferSheet({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_MissionOfferSheet> createState() => _MissionOfferSheetState();
}

class _MissionOfferSheetState extends State<_MissionOfferSheet> with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  late AnimationController _countdownCtrl;
  int _countdown = 30;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);

    _slideCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();

    _countdownCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 30));
    _countdownCtrl.forward();
    _countdownCtrl.addListener(() {
      final remaining = 30 - (_countdownCtrl.value * 30).floor();
      if (mounted && remaining != _countdown) {
        setState(() => _countdown = remaining);
        if (remaining <= 0) widget.onReject();
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _slideCtrl.dispose();
    _countdownCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(widget.data['price']?.toString() ?? '0') ?? 0.0;
    final pack = widget.data['pack_name']?.toString() ?? 'GoWash';
    final vehicle = widget.data['vehicle_type']?.toString() ?? 'Véhicule';
    final bookingId = (widget.data['bookingId']?.toString() ?? '').substring(0, 8).toUpperCase();

    return SlideTransition(
      position: _slideAnim,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0D1830), Color(0xFF111E35), Color(0xFF091220)],
          ),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [

          // ── Handle bar ──
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 4),
            width: 40, height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ── Header ──
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(children: [
              // Pulsing icon
              AnimatedBuilder(
                animation: _pulseCtrl,
                builder: (_, __) => Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(colors: [Color(0xFF00E5B0), Color(0xFF00703F)]),
                    boxShadow: [BoxShadow(
                      color: const Color(0xFF00C07F).withOpacity(0.3 + 0.2 * _pulseCtrl.value),
                      blurRadius: 20 + 10 * _pulseCtrl.value,
                      spreadRadius: 2,
                    )],
                  ),
                  child: const Icon(Icons.local_car_wash_rounded, color: Colors.white, size: 26),
                ),
              ),
              const SizedBox(width: 14),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Nouvelle Mission', style: GoogleFonts.outfit(
                  color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: -0.5)),
                Text('GoWash · Confirmation requise', style: GoogleFonts.inter(
                  color: const Color(0xFF00E5B0), fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
              const Spacer(),

              // Countdown ring
              AnimatedBuilder(
                animation: _countdownCtrl,
                builder: (_, __) => SizedBox(
                  width: 52, height: 52,
                  child: Stack(alignment: Alignment.center, children: [
                    CircularProgressIndicator(
                      value: 1 - _countdownCtrl.value,
                      backgroundColor: Colors.white.withOpacity(0.08),
                      valueColor: AlwaysStoppedAnimation(
                        _countdown > 10 ? const Color(0xFF00C07F) : const Color(0xFFFF5252),
                      ),
                      strokeWidth: 3,
                    ),
                    Text(
                      '$_countdown',
                      style: GoogleFonts.outfit(
                        color: _countdown > 10 ? Colors.white : const Color(0xFFFF5252),
                        fontWeight: FontWeight.w900, fontSize: 16,
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
          ),

          // ── Divider ──
          Container(
            margin: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
            height: 1,
            color: Colors.white.withOpacity(0.07),
          ),

          // ── Info grid ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              _infoCell(Icons.water_drop_rounded, 'Pack', pack),
              const SizedBox(width: 12),
              _infoCell(Icons.directions_car_rounded, 'Véhicule', vehicle),
              const SizedBox(width: 12),
              _infoCell(Icons.confirmation_number_outlined, 'Ref', '#$bookingId'),
            ]),
          ),

          const SizedBox(height: 16),

          // ── Price highlight ──
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                colors: [const Color(0xFF00703F).withOpacity(0.3), const Color(0xFF00C07F).withOpacity(0.15)],
              ),
              border: Border.all(color: const Color(0xFF00C07F).withOpacity(0.3)),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.payments_rounded, color: Color(0xFF00E5B0), size: 20),
              const SizedBox(width: 10),
              Text('Gain estimé:', style: GoogleFonts.inter(color: Colors.white.withOpacity(0.6), fontSize: 13)),
              const SizedBox(width: 8),
              Text('${price.toStringAsFixed(0)} MAD',
                style: GoogleFonts.outfit(color: const Color(0xFF00E5B0), fontWeight: FontWeight.w900, fontSize: 26, letterSpacing: -0.5)),
            ]),
          ),

          const SizedBox(height: 24),

          // ── Action buttons ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              // Reject
              Expanded(
                flex: 2,
                child: GestureDetector(
                  onTap: widget.onReject,
                  child: Container(
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.redAccent.withOpacity(0.4), width: 1.5),
                      color: Colors.redAccent.withOpacity(0.08),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.close_rounded, color: Colors.redAccent, size: 20),
                      const SizedBox(width: 8),
                      Text('Refuser', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.w700, fontSize: 15)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Accept
              Expanded(
                flex: 3,
                child: GestureDetector(
                  onTap: widget.onAccept,
                  child: AnimatedBuilder(
                    animation: _pulseCtrl,
                    builder: (_, __) => Container(
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00E5B0), Color(0xFF00C07F), Color(0xFF007A52)],
                        ),
                        boxShadow: [BoxShadow(
                          color: const Color(0xFF00C07F).withOpacity(0.3 + 0.2 * _pulseCtrl.value),
                          blurRadius: 20 + 8 * _pulseCtrl.value,
                          spreadRadius: 2,
                        )],
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.check_rounded, color: Colors.white, size: 22),
                        const SizedBox(width: 8),
                        Text('Accepter', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),

          SizedBox(height: MediaQuery.of(context).padding.bottom + 20),
        ]),
      ),
    );
  }

  Widget _infoCell(IconData icon, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.07)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: const Color(0xFF00E5B0)),
          const SizedBox(height: 6),
          Text(label, style: GoogleFonts.inter(color: Colors.white.withOpacity(0.35), fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
          const SizedBox(height: 2),
          Text(value, style: GoogleFonts.inter(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }
}

