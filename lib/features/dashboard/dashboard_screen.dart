import 'package:driver_app/core/constants/app_assets.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/data/models.dart';
import 'package:driver_app/core/domain/driver_availability.dart';
import 'package:driver_app/core/repositories/mission_repository.dart';
import 'package:driver_app/core/services/driver_location_tracker.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/state/driver_availability_controller.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:driver_app/core/widgets/map_widget.dart';
import 'package:driver_app/features/missions/mission_tracking_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.availabilityController,
    this.skipInitialFetch = false,
  });

  final DriverAvailabilityController? availabilityController;
  final bool skipInitialFetch;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  final _sheetCtrl = DraggableScrollableController();
  final _socket = DriverSocketService.instance;
  final _missionRepo = MissionRepository.instance;
  final _tracker = DriverLocationTracker.instance;

  LatLng? _confirmedPos;
  String? _gpsError;
  GoogleMapController? _mapCtrl;

  bool _fetching = false;
  String? _fetchError;

  late AnimationController _pulseCtrl;

  DriverAvailabilityController get _availability =>
      widget.availabilityController ?? DriverAvailabilityController.instance;

  DriverAvailabilityState get _availState => _availability.state;
  String get _driverName => DriverStore.instance.driverName ?? 'Chauffeur';

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    final initialPos = _tracker.currentPosition;
    if (initialPos != null) {
      _confirmedPos = LatLng(initialPos.latitude, initialPos.longitude);
    }
    _gpsError = _tracker.lastError;
    _tracker.addListener(_onLocationChanged);
    _availability.addListener(_onAvailabilityChanged);
    DriverStore.instance.addListener(_onStoreChanged);

    if (!widget.skipInitialFetch && _availState.isEffectivelyOnline) {
      _startRealGps();
    }
    if (!widget.skipInitialFetch) {
      _fetchActiveMissions();
    }

    // Real-time GoWash status sync into DriverStore (single offer modal lives in main.dart).
    _socket.onBookingStatusUpdate = (bookingId, status) {
      if (!mounted) return;
      if (status == 'completed' || status == 'cancelled') {
        DriverStore.instance.removeMission(bookingId);
      } else {
        final step = switch (status) {
          'enroute' => DeliveryStep.enRoute,
          'surplace' => DeliveryStep.arrived,
          'washing' => DeliveryStep.delivered,
          _ => DeliveryStep.accepted,
        };
        DriverStore.instance
            .updateMissionStatus(bookingId, MissionStatus.active, step);
      }
    };
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _onAvailabilityChanged() {
    if (mounted) setState(() {});
  }

  void _onLocationChanged() {
    if (!mounted) return;
    final pos = _tracker.currentPosition;
    setState(() {
      _confirmedPos = pos != null ? LatLng(pos.latitude, pos.longitude) : null;
      _gpsError = _tracker.lastError;
    });
  }

  Future<void> _fetchActiveMissions() async {
    if (_fetching || _availState.isOffline) return;
    if (mounted) {
      setState(() {
        _fetching = true;
        _fetchError = null;
      });
    }

    String? firstError;
    try {
      final goWashSnap = await _missionRepo.fetchActiveGoWashMissions();
      if (mounted) {
        DriverStore.instance.syncServiceMissions(
          ServiceType.goWash,
          goWashSnap.activeMissions,
        );
        // Forward fresh pending offers ONLY when confirmed eligible for missions.
        if (_availState.isEligibleForMissions) {
          for (final offer in goWashSnap.pendingOffers) {
            final id = offer['bookingId']?.toString() ?? '';
            if (id.isNotEmpty &&
                !MissionOfferCoordinator.instance.isGoWashAccepted(id) &&
                MissionOfferCoordinator.instance.markGoWashShown(id)) {
              DriverSocketService.onBookingAssignedGlobal?.call(offer);
            }
          }
        }
      }
    } catch (e) {
      firstError ??= 'Impossible de synchroniser les missions GoWash.';
      if (kDebugMode) debugPrint('Active GoWash fetch error: $e');
    }

    try {
      final activeGoEat = await _missionRepo.fetchActiveGoEatMission();
      if (mounted) {
        DriverStore.instance.syncServiceMissions(
          ServiceType.goEat,
          activeGoEat == null ? const [] : [activeGoEat],
        );
      }
    } catch (e) {
      firstError ??= 'Impossible de synchroniser la livraison GoEat active.';
      if (kDebugMode) debugPrint('Active GoEat fetch error: $e');
    }

    if (mounted) {
      setState(() {
        _fetching = false;
        _fetchError = firstError;
      });
    }
  }

  @override
  void dispose() {
    _socket.onBookingStatusUpdate = null;
    _tracker.removeListener(_onLocationChanged);
    _availability.removeListener(_onAvailabilityChanged);
    DriverStore.instance.removeListener(_onStoreChanged);
    _pulseCtrl.dispose();
    _sheetCtrl.dispose();
    super.dispose();
  }

  Future<void> _startRealGps({bool recenter = false}) async {
    if (!_availState.isEffectivelyOnline) {
      if (!recenter) return;
      final pos = await _tracker.fetchOneShotPositionForMap();
      if (pos != null && mounted && _mapCtrl != null) {
        await _mapCtrl!.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(pos.latitude, pos.longitude), 15.0),
        );
      }
      return;
    }

    await _tracker.startForegroundTracking(forceInitialFix: recenter);
    if (recenter && mounted && _confirmedPos != null && _mapCtrl != null) {
      await _mapCtrl!.animateCamera(
        CameraUpdate.newLatLngZoom(_confirmedPos!, 15.0),
      );
    }
  }

  Future<void> _handleStartShift() async {
    final driverId = DriverStore.instance.driverId ?? _availState.driverId ?? '';
    if (driverId.isEmpty) return;
    final ok = await _availability.startShift(driverId);
    if (ok && mounted) {
      await _fetchActiveMissions();
    }
  }

  Future<void> _handleEndShift() async {
    final ok = await _availability.endShift();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Terminez votre mission en cours avant de terminer votre service.',
          ),
          backgroundColor: Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  Future<void> _handleRetryConnection() async {
    final ok = await _availability.retryConnection();
    if (ok && mounted && _availState.isEffectivelyOnline) {
      await _fetchActiveMissions();
    }
  }

  Color _statusColor(DriverDisplayStatus status) => switch (status) {
        DriverDisplayStatus.online => AppColors.success,
        DriverDisplayStatus.onMission => AppColors.info,
        DriverDisplayStatus.verifying => AppColors.warning,
        DriverDisplayStatus.unstable => Colors.orange.shade700,
        DriverDisplayStatus.offline => AppColors.danger,
        DriverDisplayStatus.offShift => AppColors.textHint,
      };

  @override
  Widget build(BuildContext context) {
    final store = DriverStore.instance;
    final avail = _availState;
    final displayStatus = avail.displayStatus;
    final statusColor = _statusColor(displayStatus);
    final gpsWarning = avail.gpsWarningLabel;

    final storeMissions = store.missions;
    final active =
        storeMissions.where((m) => m.status == MissionStatus.active).toList();
    final pending =
        storeMissions.where((m) => m.status == MissionStatus.pending).toList();
    final completed = storeMissions
        .where((m) => m.status == MissionStatus.completed)
        .toList();

    final showLiveSheet = avail.isEffectivelyOnline;
    final showOfflineCard = displayStatus == DriverDisplayStatus.offline;
    final showVerifyingCard = displayStatus == DriverDisplayStatus.verifying;
    final showOffShiftCard = displayStatus == DriverDisplayStatus.offShift;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(children: [
          Positioned.fill(
            child: MapWidget(
              driverPosition: _confirmedPos,
              zoom: 15.0,
              showControls: true,
              onMapCreated: (c) => _mapCtrl = c,
            ),
          ),

          // ── Top floating header (NON-INTERACTIVE automatic status indicator) ──
          Positioned(
            top: MediaQuery.of(context).padding.top + 10,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.text.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: AppColors.gradientPrimary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(AppAssets.logo, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$_driverName 👋',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (_, _) =>
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                  boxShadow:
                                      displayStatus == DriverDisplayStatus.online ||
                                              displayStatus ==
                                                  DriverDisplayStatus.onMission
                                          ? [
                                              BoxShadow(
                                                color: statusColor.withValues(
                                                    alpha:
                                                        0.5 * _pulseCtrl.value +
                                                            0.2),
                                                blurRadius: 6,
                                              ),
                                            ]
                                          : null,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                avail.displayLabel,
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                  color: statusColor,
                                ),
                              ),
                            ]),
                          ),
                          if (gpsWarning != null)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.location_off_rounded,
                                  size: 11, color: Colors.orange.shade800),
                              const SizedBox(width: 3),
                              Text(
                                gpsWarning,
                                style: GoogleFonts.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.orange.shade800,
                                ),
                              ),
                            ]),
                        ],
                      ),
                    ],
                  ),
                ),
                // Non-interactive connection status pill (zero manual toggle!)
                Semantics(
                  liveRegion: true,
                  label: 'Statut automatique: ${avail.displayLabel}',
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border:
                          Border.all(color: statusColor.withValues(alpha: 0.28)),
                    ),
                    child: Icon(
                      switch (displayStatus) {
                        DriverDisplayStatus.online => Icons.wifi_rounded,
                        DriverDisplayStatus.onMission =>
                          Icons.navigation_rounded,
                        DriverDisplayStatus.verifying => Icons.sync_rounded,
                        DriverDisplayStatus.unstable =>
                          Icons.network_check_rounded,
                        DriverDisplayStatus.offline => Icons.wifi_off_rounded,
                        DriverDisplayStatus.offShift => Icons.schedule_rounded,
                      },
                      size: 18,
                      color: statusColor,
                    ),
                  ),
                ),
              ]),
            ),
          ),

          // ── Floating Stats Row ──
          if (showLiveSheet)
            Positioned(
              top: MediaQuery.of(context).padding.top + 82,
              left: 16,
              right: 16,
              child: Row(children: [
                Expanded(
                  child: _FloatStat(
                    label: 'Gains du jour',
                    value: '${store.totalEarnings.toStringAsFixed(0)} DH',
                    icon: Icons.trending_up_rounded,
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FloatStat(
                    label: 'Missions actives',
                    value: '${active.length}',
                    icon: Icons.assignment_rounded,
                    color: AppColors.info,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FloatStat(
                    label: 'Terminées',
                    value: '${completed.length}',
                    icon: Icons.check_circle_rounded,
                    color: AppColors.primary,
                  ),
                ),
              ]),
            ),

          // ── GPS error chip ──
          if (_gpsError != null && avail.shiftState == DriverShiftState.onShift)
            Positioned(
              top: MediaQuery.of(context).padding.top +
                  (showLiveSheet ? 142 : 84),
              left: 16,
              right: 16,
              child: Material(
                color: const Color(0xFF7F1D1D),
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    const Icon(Icons.location_off_rounded,
                        color: Colors.white, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _gpsError!,
                        style: GoogleFonts.inter(
                            fontSize: 11, color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _startRealGps(recenter: true),
                      child: Text(
                        'Réessayer',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),

          // ── Recenter GPS button (mobile only) ──
          if (!kIsWeb)
            Positioned(
              right: 16,
              bottom: showLiveSheet
                  ? MediaQuery.of(context).size.height * 0.36
                  : 235,
              child: FloatingActionButton.small(
                heroTag: 'dashboard_recenter_gps',
                tooltip: 'Recentrer sur ma position',
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.primary,
                onPressed: () => _startRealGps(recenter: true),
                child: const Icon(Icons.my_location_rounded),
              ),
            ),

          // ── State-driven bottom area ──
          if (showLiveSheet)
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
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 30,
                      offset: Offset(0, -8),
                    ),
                  ],
                ),
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: AppColors.divider,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mes missions',
                              style: GoogleFonts.outfit(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.text,
                              ),
                            ),
                            Text(
                              _fetching
                                  ? 'Synchronisation...'
                                  : "En attente d'assignation",
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualiser les missions',
                        onPressed: _fetching ? null : _fetchActiveMissions,
                        icon: _fetching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.primary,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded,
                                color: AppColors.primary),
                      ),
                    ]),
                    if (_fetchError != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 16, color: AppColors.danger),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _fetchError!,
                              style: GoogleFonts.inter(
                                fontSize: 11,
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _fetchActiveMissions,
                            child: const Text('Réessayer'),
                          ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (active.isNotEmpty) ...[
                      const _SectionLabel('EN COURS', AppColors.primary),
                      const SizedBox(height: 10),
                      ...active.map(
                        (m) => _ActiveMiniCard(
                          mission: m,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    MissionTrackingScreen(mission: m),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const _SectionLabel('DISPONIBLES', AppColors.textSecondary),
                    const SizedBox(height: 12),
                    if (pending.isEmpty && active.isEmpty)
                      _EmptyRadar()
                    else if (pending.isNotEmpty)
                      ...pending.map(
                        (m) => _ActiveMiniCard(
                          mission: m,
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    MissionTrackingScreen(mission: m),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                    if (active.isEmpty) ...[
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _handleEndShift,
                          icon: const Icon(Icons.stop_circle_outlined, size: 18),
                          label: const Text('Terminer mon service'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: BorderSide(
                                color: AppColors.danger.withValues(alpha: 0.4)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else if (showOfflineCard)
            _OfflineConnectionCard(
              activeMissions: active,
              statusMessage: avail.statusMessage,
              canEndShift: avail.shiftState == DriverShiftState.onShift &&
                  active.isEmpty,
              onRetry: _handleRetryConnection,
              onEndShift: _handleEndShift,
              onOpenMission: (m) async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MissionTrackingScreen(mission: m),
                  ),
                );
                if (mounted) setState(() {});
              },
            )
          else if (showVerifyingCard)
            const _VerifyingConnectionCard()
          else if (showOffShiftCard)
            _OffShiftCard(
              onStartShift: _handleStartShift,
            )
          else
            _UnstableConnectionCard(
              onRetry: _handleRetryConnection,
              canEndShift: avail.shiftState == DriverShiftState.onShift &&
                  active.isEmpty,
              onEndShift: _handleEndShift,
            ),
        ]),
      ),
    );
  }
}

class _FloatStat extends StatelessWidget {
  const _FloatStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label, value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.text.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textHint,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ]),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
            letterSpacing: 1,
          ),
        ),
      ]);
}

class _ActiveMiniCard extends StatelessWidget {
  const _ActiveMiniCard({required this.mission, required this.onTap});
  final Mission mission;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                mission.service.color.withValues(alpha: 0.08),
                AppColors.surface,
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: mission.service.color.withValues(alpha: 0.3),
              width: 1.5,
            ),
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    mission.service.color,
                    mission.service.color.withValues(alpha: 0.7),
                  ],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(mission.service.icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mission.pickupAddress,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.text,
                    ),
                  ),
                  Text(
                    '${mission.price.toStringAsFixed(0)} DH · ${mission.currentStep.label}',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: mission.service.color,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  'Ouvrir',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 10,
                  color: AppColors.primary,
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _EmptyRadar extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: AppColors.gradientPrimary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 20,
                ),
              ],
            ),
            child: const Icon(Icons.radar_rounded,
                color: Colors.white, size: 32),
          ),
          const SizedBox(height: 16),
          Text(
            'En attente de missions...',
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Les nouvelles missions apparaîtront ici\nquand l\'admin vous les assigne.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
        ]),
      );
}

class _OfflineConnectionCard extends StatelessWidget {
  const _OfflineConnectionCard({
    required this.activeMissions,
    this.statusMessage,
    required this.canEndShift,
    required this.onRetry,
    required this.onEndShift,
    required this.onOpenMission,
  });

  final List<Mission> activeMissions;
  final String? statusMessage;
  final bool canEndShift;
  final VoidCallback onRetry;
  final VoidCallback onEndShift;
  final ValueChanged<Mission> onOpenMission;

  @override
  Widget build(BuildContext context) => Positioned(
        bottom: 24,
        left: 20,
        right: 20,
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.text.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.wifi_off_rounded,
                  color: AppColors.danger, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              'Vous êtes hors connexion',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              statusMessage ??
                  'Vérifiez votre connexion Internet pour recevoir de nouvelles missions.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            if (activeMissions.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...activeMissions.map(
                (m) => _ActiveMiniCard(
                  mission: m,
                  onTap: () => onOpenMission(m),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                label: Text(
                  'Réessayer',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            if (canEndShift) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onEndShift,
                child: Text(
                  'Terminer mon service',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ),
            ],
          ]),
        ),
      );
}

class _VerifyingConnectionCard extends StatelessWidget {
  const _VerifyingConnectionCard();

  @override
  Widget build(BuildContext context) => Positioned(
        bottom: 24,
        left: 20,
        right: 20,
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.text.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Vérification de la connexion…',
                style: GoogleFonts.outfit(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ),
          ]),
        ),
      );
}

class _OffShiftCard extends StatelessWidget {
  const _OffShiftCard({required this.onStartShift});
  final VoidCallback onStartShift;

  @override
  Widget build(BuildContext context) => Positioned(
        bottom: 24,
        left: 20,
        right: 20,
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.text.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.schedule_rounded,
                  color: AppColors.primary, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              'Hors service',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Démarrez votre service pour activer le suivi et recevoir des missions.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: onStartShift,
                icon: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                label: Text(
                  'Démarrer mon service',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _UnstableConnectionCard extends StatelessWidget {
  const _UnstableConnectionCard({
    required this.onRetry,
    required this.canEndShift,
    required this.onEndShift,
  });

  final VoidCallback onRetry;
  final bool canEndShift;
  final VoidCallback onEndShift;

  @override
  Widget build(BuildContext context) => Positioned(
        bottom: 24,
        left: 20,
        right: 20,
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.text.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              'Connexion instable',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.orange.shade800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Reconnexion automatique en cours…',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onRetry,
                child: const Text('Réessayer'),
              ),
            ),
            if (canEndShift) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onEndShift,
                child: Text(
                  'Terminer mon service',
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ),
            ],
          ]),
        ),
      );
}
