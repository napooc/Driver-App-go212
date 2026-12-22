import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:driver_app/core/widgets/offer_countdown.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/config/app_config.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<bool>? onAvailability;
  const DashboardScreen({super.key, this.onAvailability});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isOnline = true;
  final _sheetCtrl = DraggableScrollableController();
  // Null until real GPS arrives — prevents phantom Casablanca marker
  LatLng? _confirmedPos;
  StreamSubscription<Position>? _gpsStream;
  GoogleMapController? _camera;
  String? _gpsError;
  bool _locating = false;
  bool _fetching = true;
  bool _failed = false;
  void _toggle(bool value) {
    setState(() => _isOnline = value);
    widget.onAvailability?.call(value);
  }

  // ── Driver info (from store) ─────────────────────────────────
  String get _driverName => DriverStore.instance.driverName ?? 'Chauffeur';
  String get _driverId => DriverStore.instance.driverId ?? '';

  // ── Real mission list — populated from socket events and API ────
  double _totalEarnings = 0;

  final _socket = DriverSocketService.instance;

  @override
  void initState() {
    super.initState();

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
      const storage = AppStorage.instance;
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
                for (final key in ['offerExpiresAt', 'offer_expires_at', 'expiresAt', 'expires_at'])
                  if (b.containsKey(key)) key: b[key],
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
                currentStep: b['status'] == 'enroute'
                    ? DeliveryStep.enRoute
                    : b['status'] == 'surplace'
                        ? DeliveryStep.arrived
                        : b['status'] == 'washing'
                            ? DeliveryStep.arrived
                            : DeliveryStep.accepted,
              );
              DriverStore.instance.addMission(newMission);
            }
          }
        }
      } else {
        _failed = true;
      }
    } catch (e) {
      _failed = true;
      debugPrint('Error fetching active missions: $e');
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  @override
  void dispose() {
    DriverStore.instance.removeListener(_onStoreChanged);
    _sheetCtrl.dispose();
    _gpsStream?.cancel();
    super.dispose();
  }

  // ── Real GPS ─────────────────────────────────────────────────

  void _locationFailed(String message) {
    if (!mounted) return;
    setState(() => _gpsError = message);
  }

  Future<void> _startRealGps() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _gpsError = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _locationFailed('Activez la localisation dans les réglages Android.');
        return;
      }
      if (!await _socket.requestLocationPermission()) {
        _locationFailed('Autorisez la localisation pour GO212 Driver.');
        return;
      }
      if (!mounted) return;
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high, timeLimit: const Duration(seconds: 15));
      if (!mounted) return;
      final point = LatLng(pos.latitude, pos.longitude);
      final unchanged = _confirmedPos == point;
      setState(() => _confirmedPos = point);
      // MapWidget follows a new fix. Recenter even if the driver has not moved.
      if (unchanged && _camera != null) {
        unawaited(_camera!.animateCamera(CameraUpdate.newLatLngZoom(point, 15)));
      }
      _gpsStream ??= Geolocator.getPositionStream(
              locationSettings:
                  const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5))
          .listen((p) {
        if (!mounted) return;
        setState(() {
          _confirmedPos = LatLng(p.latitude, p.longitude);
          _gpsError = null;
        });
        if (_driverId.isNotEmpty) {
          DriverSocketService.instance.sendDriverLocation(_driverId, p.latitude, p.longitude);
        }
      }, onError: (Object error) {
        _gpsStream = null;
        _locationFailed('Signal GPS interrompu.');
      }, onDone: () {
        _gpsStream = null;
      }, cancelOnError: true);
    } on TimeoutException {
      _locationFailed('Aucune nouvelle position GPS reçue.');
    } catch (e) {
      _locationFailed('Position indisponible.');
      if (kDebugMode) debugPrint('Dashboard GPS error: $e');
    } finally {
      if (mounted) setState(() => _locating = false);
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
      const storage = AppStorage.instance;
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
      const storage = AppStorage.instance;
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
    final active = storeMissions.where((m) => m.status == MissionStatus.active).toList();
    final pending = storeMissions.where((m) => m.status == MissionStatus.pending).toList();
    final completed = storeMissions.where((m) => m.status == MissionStatus.completed).toList();

    Future<void> track(Mission mission) async {
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => MissionTrackingScreen(mission: mission)));
      if (mounted) setState(() {});
    }

    return Scaffold(
        body: SafeArea(
            bottom: false,
            child: LayoutBuilder(builder: (context, space) {
              final compact = space.maxHeight < 480;
              final fraction = compact ? .28 : .32;
              final sheetHeight = space.maxHeight * fraction;
              return Stack(children: [
                Positioned.fill(
                    child: MapWidget(
                        locating: _locating,
                        driverPosition: _confirmedPos,
                        zoom: 15,
                        showControls: true,
                        onMapCreated: (map) => _camera = map,
                        insets: EdgeInsets.only(
                            top: compact ? 74 : 130, bottom: _isOnline ? sheetHeight : 88))),
                Positioned(
                    top: 10,
                    left: 12,
                    right: 12,
                    child: Panel(
                        Column(children: [
                          Row(children: [
                            const CircleAvatar(
                                backgroundColor: AppColors.softGreen,
                                foregroundColor: AppColors.primaryDark,
                                child: Icon(Icons.person_outline)),
                            const SizedBox(width: 12),
                            Expanded(
                                child:
                                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_driverName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge),
                              Text(_isOnline ? 'En ligne' : 'Hors ligne',
                                  style: TextStyle(
                                      color:
                                          _isOnline ? AppColors.primary : AppColors.textSecondary,
                                      fontSize: 13))
                            ])),
                            Semantics(
                                label: "Disponibilité",
                                child: Switch.adaptive(
                                  value: _isOnline,
                                  onChanged: _toggle,
                                  activeTrackColor: AppColors.primary,
                                  activeThumbColor: Colors.white,
                                ))
                          ]),
                          if (!compact && _isOnline) ...[
                            const Divider(height: 20),
                            Row(children: [
                              Metric('Gains', dh(_totalEarnings)),
                              Metric('En cours', '${active.length}'),
                              Metric('Terminées', '${completed.length}')
                            ])
                          ]
                        ]),
                        inset: 12)),
                if (!kIsWeb)
                  Positioned(
                      right: 14,
                      bottom: (_isOnline ? sheetHeight : 88) + 12,
                      child: IconButton.filledTonal(
                          tooltip: 'Recentrer sur ma position',
                          style: IconButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primary,
                              minimumSize: const Size.square(48)),
                          onPressed: _locating ? null : _startRealGps,
                          icon: _locating
                              ? const SizedBox.square(
                                  dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : Icon(_gpsError == null
                                  ? Icons.my_location
                                  : Icons.location_off_outlined))),
                if (_isOnline)
                  DraggableScrollableSheet(
                      controller: _sheetCtrl,
                      initialChildSize: fraction,
                      minChildSize: .14,
                      maxChildSize: .94,
                      snap: true,
                      snapSizes: [fraction, .6],
                      builder: (context, scroll) => DriverSheet(ListView(
                              controller: scroll,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(18, 8, 18, 22),
                              children: [
                                Center(
                                    child: Container(
                                        width: 36,
                                        height: 4,
                                        decoration: BoxDecoration(
                                            color: AppColors.border,
                                            borderRadius: BorderRadius.circular(4)))),
                                Row(children: [
                                  Expanded(
                                      child: Text('Missions',
                                          style: Theme.of(context).textTheme.headlineMedium)),
                                  Pill('${active.length + pending.length}'),
                                  IconButton(
                                      tooltip: 'Agrandir ou réduire',
                                      onPressed: () => _sheetCtrl.animateTo(
                                          _sheetCtrl.size > .5 ? fraction : .94,
                                          duration: const Duration(milliseconds: 230),
                                          curve: Curves.easeOut),
                                      icon: const Icon(Icons.unfold_more))
                                ]),
                                if (_gpsError != null)
                                  Notice(_gpsError!,
                                      icon: Icons.location_off_outlined, retry: _startRealGps),
                                for (final mission in [...active, ...pending])
                                  _MissionRow(mission, () => track(mission)),
                                if (_failed)
                                  Notice('Chargement GoWash impossible', retry: () {
                                    setState(() {
                                      _fetching = true;
                                      _failed = false;
                                    });
                                    _fetchActiveMissions();
                                  })
                                else if (active.isEmpty && pending.isEmpty)
                                  Notice(
                                      _fetching
                                          ? 'Chargement des missions…'
                                          : 'En attente de nouvelles missions',
                                      busy: _fetching,
                                      icon: Icons.radar)
                              ])))
                else
                  Align(
                      alignment: Alignment.bottomCenter,
                      child: DriverSheet(Padding(
                          padding: const EdgeInsets.all(16),
                          child: PrimaryButton(
                              label: 'Passer en ligne', onPressed: () => _toggle(true)))))
              ]);
            })));
  }
}

class _MissionRow extends StatelessWidget {
  final Mission mission;
  final VoidCallback open;
  const _MissionRow(this.mission, this.open);
  @override
  Widget build(BuildContext context) {
    final m = mission;
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
                onTap: open,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(m.service.icon, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(m.service.label,
                                style: Theme.of(context).textTheme.titleMedium)),
                        Pill(m.status.label),
                        const Icon(Icons.chevron_right)
                      ]),
                      for (final stop in [
                        (Icons.trip_origin, m.pickupAddress),
                        (Icons.location_on_outlined, m.destinationAddress)
                      ])
                        if (stop.$2.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(children: [
                                Icon(stop.$1, size: 17, color: AppColors.primary),
                                const SizedBox(width: 10),
                                Expanded(
                                    child:
                                        Text(stop.$2, maxLines: 2, overflow: TextOverflow.ellipsis))
                              ])),
                      const SizedBox(height: 10),
                      Wrap(spacing: 14, children: [
                        if (m.distance > 0) Text('${m.distance.toStringAsFixed(1)} km'),
                        if (m.estimatedMinutes > 0) Text('${m.estimatedMinutes} min'),
                        if (m.price > 0)
                          Text(dh(m.price),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, color: AppColors.primaryDark))
                      ])
                    ])))));
  }
}

class _MissionOfferSheet extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  const _MissionOfferSheet({required this.data, required this.onAccept, required this.onReject});
  @override
  State<_MissionOfferSheet> createState() => _MissionOfferSheetState();
}

class _MissionOfferSheetState extends State<_MissionOfferSheet> with TickerProviderStateMixin {
  late AnimationController _slideCtrl;
  late Animation<Offset> _slideAnim;
  @override
  void initState() {
    super.initState();

    _slideCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _slideCtrl.forward();
  }

  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
        position: _slideAnim,
        child: OfferCountdown(
            data: widget.data,
            accept: widget.onAccept,
            reject: widget.onReject));
  }
}
