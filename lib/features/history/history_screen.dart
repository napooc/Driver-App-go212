import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/history_models.dart';
import 'package:driver_app/core/state/history_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.controller, this.autoLoad = true});

  final HistoryController? controller;
  final bool autoLoad;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  late final HistoryController _ctrl;
  late final bool _ownsController;

  static const _filters = [
    ('all', 'Toutes'),
    ('delivered', 'Livrées'),
    ('pending_verification', 'En vérif.'),
    ('delivering', 'En cours'),
  ];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _ownsController = widget.controller == null;
    _ctrl = widget.controller ?? HistoryController();
    _ctrl.addListener(_onChanged);
    if (widget.autoLoad) {
      _ctrl.load();
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onChanged);
    if (_ownsController) _ctrl.dispose();
    _tab.dispose();
    super.dispose();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.day == b.day && a.month == b.month && a.year == b.year;

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return "Aujourd'hui";
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Hier';
    return DateFormat('EEEE d MMMM', 'fr_FR').format(d);
  }

  ({String label, Color color, Color bg, IconData icon}) _statusStyle(
      String rawStatus) {
    final meta = mapHistoryStatus(rawStatus);
    return switch (meta.category) {
      HistoryStatusCategory.success => (
          label: meta.label,
          color: AppColors.success,
          bg: const Color(0xFFDCFCE7),
          icon: Icons.check_circle_rounded,
        ),
      HistoryStatusCategory.verification => (
          label: meta.label,
          color: const Color(0xFF7C3AED),
          bg: const Color(0xFFF3E8FF),
          icon: Icons.hourglass_top_rounded,
        ),
      HistoryStatusCategory.inProgress => (
          label: meta.label,
          color: const Color(0xFFF97316),
          bg: const Color(0xFFFFF7ED),
          icon: Icons.navigation_rounded,
        ),
      HistoryStatusCategory.cancelled => (
          label: meta.label,
          color: AppColors.danger,
          bg: const Color(0xFFFEE2E2),
          icon: Icons.cancel_rounded,
        ),
      HistoryStatusCategory.neutral => (
          label: meta.label,
          color: AppColors.textSecondary,
          bg: const Color(0xFFF1F5F9),
          icon: Icons.circle_rounded,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final deliveries = _ctrl.snapshot.goEat.items;
    final washes = _ctrl.snapshot.goWash.items;
    final rides = _ctrl.snapshot.goRide.items;
    final tabUnavailable = _ctrl.isUnavailable(_tab.index);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _ctrl.load,
        color: AppColors.primary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverToBoxAdapter(
              child: Container(
                color: AppColors.background,
                child: TabBar(
                  controller: _tab,
                  indicatorColor: AppColors.primary,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w700),
                  onTap: (_) => setState(() {}),
                  tabs: const [
                    Tab(text: 'GoEat'),
                    Tab(text: 'GoWash'),
                    Tab(text: 'GoRide'),
                  ],
                ),
              ),
            ),
            if (_tab.index == 0) SliverToBoxAdapter(child: _buildFilterBar()),
            if (_ctrl.loading)
              const SliverFillRemaining(
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (_ctrl.error != null)
              SliverFillRemaining(child: _buildError(_ctrl.error!))
            else if (tabUnavailable)
              SliverFillRemaining(
                child: _buildError(
                  _ctrl.errorForTab(_tab.index) ?? 'Service indisponible',
                ),
              )
            else if (_tab.index == 0 && deliveries.isEmpty)
              SliverFillRemaining(
                child: _buildEmpty(
                  'Aucune livraison GoEat',
                  'Votre historique de livraisons\napparaîtra ici',
                  Icons.local_shipping_rounded,
                ),
              )
            else if (_tab.index == 1 && washes.isEmpty)
              SliverFillRemaining(
                child: _buildEmpty(
                  'Aucun lavage GoWash',
                  'Votre historique de lavages\napparaîtra ici',
                  Icons.water_drop_rounded,
                ),
              )
            else if (_tab.index == 2 && rides.isEmpty)
              SliverFillRemaining(
                child: _buildEmpty(
                  'Aucune loc GoRide',
                  'Votre historique GoRide\napparaîtra ici',
                  Icons.two_wheeler_rounded,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      if (_tab.index == 0) {
                        final d = deliveries[i];
                        final isNewDay = i == 0 ||
                            !_sameDay(deliveries[i - 1].createdAt, d.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(d.createdAt, i),
                            _buildDeliveryCard(d),
                          ],
                        );
                      } else if (_tab.index == 1) {
                        final w = washes[i];
                        final isNewDay = i == 0 ||
                            !_sameDay(washes[i - 1].createdAt, w.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(w.createdAt, i),
                            _buildWashCard(w),
                          ],
                        );
                      } else {
                        final r = rides[i];
                        final isNewDay = i == 0 ||
                            !_sameDay(rides[i - 1].createdAt, r.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(r.createdAt, i),
                            _buildRideCard(r),
                          ],
                        );
                      }
                    },
                    childCount: _tab.index == 0
                        ? deliveries.length
                        : (_tab.index == 1 ? washes.length : rides.length),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final top = MediaQuery.of(context).padding.top;
    final canPop = Navigator.canPop(context);
    return Container(
      padding: EdgeInsets.fromLTRB(20, top + 16, 20, 24),
      decoration: const BoxDecoration(
        gradient: AppColors.gradientPrimary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (canPop) ...[
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.arrow_back_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Historique',
                    style: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    _ctrl.snapshot.anyUnavailable
                        ? 'Totaux partiels (un service indisponible)'
                        : 'Toutes vos missions',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Actualiser',
              onPressed: _ctrl.load,
              icon: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.refresh_rounded,
                    color: Colors.white, size: 18),
              ),
            ),
          ]),
          const SizedBox(height: 20),
          // Preserve totals from available services even if one tab is unavailable.
          Row(children: [
            _HistStat(
              '${_ctrl.totalCount}',
              'Courses',
              Icons.local_shipping_rounded,
            ),
            const SizedBox(width: 10),
            _HistStat(
              '${_ctrl.totalEarned.toStringAsFixed(0)} DH',
              'Gagnés',
              Icons.payments_rounded,
            ),
            const SizedBox(width: 10),
            _HistStat(
              '${DriverStore.instance.driverRating}★',
              'Ma note',
              Icons.star_rounded,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: _filters.map((f) {
          final (id, label) = f;
          final selected = _ctrl.statusFilter == id;
          return GestureDetector(
            onTap: () => _ctrl.setStatusFilter(id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.divider,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : [],
              ),
              child: Center(
                child: Text(
                  label,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDateSeparator(DateTime date, int i) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10, top: i == 0 ? 4 : 20),
      child: Row(children: [
        Text(
          _dateLabel(date),
          style: GoogleFonts.outfit(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: AppColors.divider)),
      ]),
    );
  }

  Widget _buildDeliveryCard(GoEatDeliveryRecord d) {
    final info = _statusStyle(d.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.text.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
        border: d.status == 'pending_verification'
            ? Border.all(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.25),
                width: 1.5,
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.goEat, AppColors.goEat.withValues(alpha: 0.7)],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.goEat.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.delivery_dining_rounded,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.restaurantName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    d.deliveryAddress,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AppColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                '+${d.deliveryFee.toStringAsFixed(0)} DH',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
              Text(
                'sur ${d.totalPrice.toStringAsFixed(0)} DH',
                style:
                    GoogleFonts.inter(fontSize: 10, color: AppColors.textHint),
              ),
            ]),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: info.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(
                  info.label,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: info.color,
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Text(
              DateFormat('HH:mm').format(d.createdAt),
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
            ),
            if (d.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '· ${d.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 11, color: AppColors.textHint),
                ),
              ),
            ],
            if (d.adminVerifiedAt != null)
              Container(
                margin: const EdgeInsets.only(left: 4),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.verified_rounded,
                      size: 10, color: Color(0xFF15803D)),
                  const SizedBox(width: 3),
                  Text(
                    'Vérifié',
                    style: GoogleFonts.inter(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF15803D),
                    ),
                  ),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _buildWashCard(GoWashHistoryRecord w) {
    final info = _statusStyle(w.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.text.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.goWash,
                    AppColors.goWash.withValues(alpha: 0.7),
                  ],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.goWash.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.water_drop_rounded,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w.packName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${w.vehicleType} ${w.brandName != null ? "(${w.brandName})" : ""}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AppColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '+${w.price.toStringAsFixed(0)} DH',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.primary,
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: info.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(
                  info.label,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: info.color,
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${w.selectedDate} à ${w.selectedTime}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
              ),
            ),
            if (w.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '· ${w.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 11, color: AppColors.textHint),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _buildRideCard(GoRideHistoryRecord r) {
    final info = _statusStyle(r.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.text.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF8B5CF6),
                    const Color(0xFF8B5CF6).withValues(alpha: 0.7),
                  ],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.two_wheeler_rounded,
                  color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.motoName ?? 'Moto GoRide',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${r.durationQty} ${r.durationType} ${r.motoPlate != null ? "(${r.motoPlate})" : ""}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: AppColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '+${r.totalPrice.toStringAsFixed(0)} DH',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.primary,
              ),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: info.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(
                  info.label,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: info.color,
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${r.startDate} à ${r.startTime}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    GoogleFonts.inter(fontSize: 11, color: AppColors.textHint),
              ),
            ),
            if (r.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '· ${r.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                      fontSize: 11, color: AppColors.textHint),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  Widget _buildError(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.danger.withValues(alpha: 0.2),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: const Icon(Icons.wifi_off_rounded,
                  color: AppColors.danger, size: 34),
            ),
            const SizedBox(height: 18),
            Text(
              'Service indisponible',
              style: GoogleFonts.outfit(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _ctrl.load,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  gradient: AppColors.gradientPrimary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Réessayer',
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _buildEmpty(String title, String subtitle, IconData icon) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              gradient: AppColors.gradientPrimary,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 38),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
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

class _HistStat extends StatelessWidget {
  const _HistStat(this.value, this.label, this.icon);
  final String value, label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ]),
        ),
      );
}
