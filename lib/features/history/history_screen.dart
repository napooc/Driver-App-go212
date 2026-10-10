import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/material.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:intl/intl.dart';
import 'package:driver_app/core/services/app_storage.dart';

// ──────────────────────────────────────────────────────────────────────────────
// Model for a single completed delivery from the API
// ──────────────────────────────────────────────────────────────────────────────
class _DeliveryRecord {
  final String id;
  final String status;
  final double totalPrice;
  final double deliveryFee;
  final String deliveryAddress;
  final String restaurantName;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final DateTime? adminVerifiedAt;
  final DateTime? driverAcceptedAt;

  const _DeliveryRecord({
    required this.id,
    required this.status,
    required this.totalPrice,
    required this.deliveryFee,
    required this.deliveryAddress,
    required this.restaurantName,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    this.adminVerifiedAt,
    this.driverAcceptedAt,
  });

  factory _DeliveryRecord.fromJson(Map<String, dynamic> j) => _DeliveryRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        totalPrice: double.tryParse(j['total_price']?.toString() ?? '0') ?? 0,
        deliveryFee: double.tryParse(j['delivery_fee']?.toString() ?? '0') ?? 0,
        deliveryAddress: j['delivery_address']?.toString() ?? '',
        restaurantName: j['restaurant_name']?.toString() ?? 'Restaurant',
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
        adminVerifiedAt: j['admin_verified_at'] != null
            ? DateTime.tryParse(j['admin_verified_at'].toString())
            : null,
        driverAcceptedAt: j['driver_accepted_at'] != null
            ? DateTime.tryParse(j['driver_accepted_at'].toString())
            : null,
      );
}

// ──────────────────────────────────────────────────────────────────────────────
// Models for GoWash and GoRide
// ──────────────────────────────────────────────────────────────────────────────
class _WashRecord {
  final String id;
  final String status;
  final double price;
  final String vehicleType;
  final String packName;
  final String? brandName;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final String selectedDate;
  final String selectedTime;

  const _WashRecord({
    required this.id,
    required this.status,
    required this.price,
    required this.vehicleType,
    required this.packName,
    this.brandName,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    required this.selectedDate,
    required this.selectedTime,
  });

  factory _WashRecord.fromJson(Map<String, dynamic> j) => _WashRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        price: double.tryParse(j['price']?.toString() ?? '0') ?? 0,
        vehicleType: j['vehicle_type']?.toString() ?? '',
        packName: j['pack_name']?.toString() ?? '',
        brandName: j['brand_name']?.toString(),
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
        selectedDate: j['selected_date']?.toString() ?? '',
        selectedTime: j['selected_time']?.toString() ?? '',
      );
}

class _RideRecord {
  final String id;
  final String status;
  final double totalPrice;
  final String durationType;
  final int durationQty;
  final String? motoName;
  final String? motoPlate;
  final String? clientName;
  final String? clientPhone;
  final DateTime createdAt;
  final String startDate;
  final String startTime;

  const _RideRecord({
    required this.id,
    required this.status,
    required this.totalPrice,
    required this.durationType,
    required this.durationQty,
    this.motoName,
    this.motoPlate,
    this.clientName,
    this.clientPhone,
    required this.createdAt,
    required this.startDate,
    required this.startTime,
  });

  factory _RideRecord.fromJson(Map<String, dynamic> j) => _RideRecord(
        id: j['id']?.toString() ?? '',
        status: j['status']?.toString() ?? '',
        totalPrice: double.tryParse(j['total_price']?.toString() ?? '0') ?? 0,
        durationType: j['duration_type']?.toString() ?? '',
        durationQty: int.tryParse(j['duration_qty']?.toString() ?? '1') ?? 1,
        motoName: j['moto_name']?.toString(),
        motoPlate: j['moto_plate']?.toString(),
        clientName: j['client_name']?.toString(),
        clientPhone: j['client_phone']?.toString(),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
        startDate: j['start_date']?.toString() ?? '',
        startTime: j['start_time']?.toString() ?? '',
      );
}

// ──────────────────────────────────────────────────────────────────────────────
// HISTORY SCREEN
// ──────────────────────────────────────────────────────────────────────────────
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _loading = true;
  String? _error;
  List<_DeliveryRecord> _deliveries = [];
  List<_WashRecord> _washBookings = [];
  List<_RideRecord> _rideBookings = [];
  String _statusFilter = 'all';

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
    _fetchHistory();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  // ── API call ───────────────────────────────────────────────────────────────
  Future<void> _fetchHistory() async {
    setState(() { _loading = true; _error = null; });
    try {
      final storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (token == null) {
        setState(() { _error = 'Non authentifié'; _loading = false; });
        return;
      }

      final goeatUrl = Uri.parse(
        '${AppConfig.baseUrl}/api/goeat/driver/deliveries'
        '${_statusFilter != 'all' ? '?status=$_statusFilter' : ''}',
      );
      final gowashUrl = Uri.parse('${AppConfig.baseUrl}/api/v1/gowash/driver/bookings/history');
      final gorideUrl = Uri.parse('${AppConfig.baseUrl}/api/v1/goride/driver/bookings/history');

      final headers = {'Authorization': 'Bearer $token'};

      final futures = await Future.wait([
        http.get(goeatUrl, headers: headers).timeout(const Duration(seconds: 12)),
        http.get(gowashUrl, headers: headers).timeout(const Duration(seconds: 12)),
        http.get(gorideUrl, headers: headers).timeout(const Duration(seconds: 12)),
      ].map((f) => f.catchError((_) => http.Response('{}', 500))));

      final goeatRes = futures[0];
      final gowashRes = futures[1];
      final gorideRes = futures[2];

      List<_DeliveryRecord> deliveries = [];
      List<_WashRecord> washBookings = [];
      List<_RideRecord> rideBookings = [];

      if (goeatRes.statusCode == 200) {
        final body = jsonDecode(goeatRes.body);
        final list = (body['data'] as List?) ?? [];
        deliveries = list.map((j) => _DeliveryRecord.fromJson(j as Map<String, dynamic>)).toList();
      }
      if (gowashRes.statusCode == 200) {
        final body = jsonDecode(gowashRes.body);
        final list = (body['data'] as List?) ?? [];
        washBookings = list.map((j) => _WashRecord.fromJson(j as Map<String, dynamic>)).toList();
      }
      if (gorideRes.statusCode == 200) {
        final body = jsonDecode(gorideRes.body);
        final list = (body['data'] as List?) ?? [];
        rideBookings = list.map((j) => _RideRecord.fromJson(j as Map<String, dynamic>)).toList();
      }

      setState(() {
        _deliveries = deliveries;
        _washBookings = washBookings;
        _rideBookings = rideBookings;
        _loading = false;
        if (goeatRes.statusCode != 200 && _tab.index == 0) _error = 'Erreur GoEat';
      });
    } catch (e) {
      setState(() { _error = e.toString().split('\n').first; _loading = false; });
    }
  }

  // ── Stats ──────────────────────────────────────────────────────────────────
  int get _totalDeliveries => _deliveries.length + _washBookings.length + _rideBookings.length;
  double get _totalEarned => 
      _deliveries.fold(0.0, (s, d) => s + d.deliveryFee) +
      _washBookings.fold(0.0, (s, w) => s + w.price) +
      _rideBookings.fold(0.0, (s, r) => s + r.totalPrice);

  // ── Date grouping ──────────────────────────────────────────────────────────
  bool _sameDay(DateTime a, DateTime b) =>
      a.day == b.day && a.month == b.month && a.year == b.year;

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return "Aujourd'hui";
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Hier';
    return DateFormat('EEEE d MMMM', 'fr_FR').format(d);
  }

  // ── Status helpers ─────────────────────────────────────────────────────────
  ({String label, Color color, Color bg, IconData icon}) _statusInfo(String status) =>
      switch (status) {
        'delivered'            => (label: 'Livré ✓',        color: AppColors.success,             bg: const Color(0xFFDCFCE7), icon: Icons.check_circle_rounded),
        'pending_verification' => (label: '⏳ Vérification', color: const Color(0xFF7C3AED),       bg: const Color(0xFFF3E8FF), icon: Icons.hourglass_top_rounded),
        'delivering'           => (label: 'En livraison',   color: const Color(0xFFF97316),       bg: const Color(0xFFFFF7ED), icon: Icons.navigation_rounded),
        'cancelled'            => (label: 'Annulé',         color: AppColors.danger,              bg: const Color(0xFFFEE2E2), icon: Icons.cancel_rounded),
        _                      => (label: status,            color: AppColors.textSecondary,       bg: const Color(0xFFF1F5F9), icon: Icons.circle_rounded),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _fetchHistory,
        color: AppColors.primary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            // ── Premium header ──
            SliverToBoxAdapter(child: _buildHeader()),

            // ── Tab Bar ──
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

            // ── Filter chips (only for GoEat currently) ──
            if (_tab.index == 0) SliverToBoxAdapter(child: _buildFilterBar()),

            // ── Body ──
            if (_loading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (_error != null)
              SliverFillRemaining(child: _buildError())
            else if (_tab.index == 0 && _deliveries.isEmpty)
              SliverFillRemaining(child: _buildEmpty('Aucune livraison GoEat', 'Votre historique de livraisons\napparaîtra ici', Icons.local_shipping_rounded))
            else if (_tab.index == 1 && _washBookings.isEmpty)
              SliverFillRemaining(child: _buildEmpty('Aucun lavage GoWash', 'Votre historique de lavages\napparaîtra ici', Icons.water_drop_rounded))
            else if (_tab.index == 2 && _rideBookings.isEmpty)
              SliverFillRemaining(child: _buildEmpty('Aucune loc GoRide', 'Votre historique GoRide\napparaîtra ici', Icons.two_wheeler_rounded))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      if (_tab.index == 0) {
                        final d = _deliveries[i];
                        final isNewDay = i == 0 || !_sameDay(_deliveries[i - 1].createdAt, d.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(d.createdAt, i),
                            _buildDeliveryCard(d),
                          ],
                        );
                      } else if (_tab.index == 1) {
                        final w = _washBookings[i];
                        final isNewDay = i == 0 || !_sameDay(_washBookings[i - 1].createdAt, w.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(w.createdAt, i),
                            _buildWashCard(w),
                          ],
                        );
                      } else {
                        final r = _rideBookings[i];
                        final isNewDay = i == 0 || !_sameDay(_rideBookings[i - 1].createdAt, r.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(r.createdAt, i),
                            _buildRideCard(r),
                          ],
                        );
                      }
                    },
                    childCount: _tab.index == 0 ? _deliveries.length : (_tab.index == 1 ? _washBookings.length : _rideBookings.length),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── HEADER ─────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, top + 16, 20, 24),
      decoration: const BoxDecoration(
        gradient: AppColors.gradientPrimary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back + title
          Row(children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 38, height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Historique', style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                Text('Toutes vos livraisons GoEat', style: GoogleFonts.inter(fontSize: 12, color: Colors.white.withOpacity(0.7))),
              ],
            )),
            // Refresh button
            GestureDetector(
              onTap: _fetchHistory,
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
              ),
            ),
          ]),
          const SizedBox(height: 20),

          // Stat cards
          Row(children: [
            _HistStat('$_totalDeliveries', 'Courses', Icons.local_shipping_rounded),
            const SizedBox(width: 10),
            _HistStat('${_totalEarned.toStringAsFixed(0)} DH', 'Gagnés', Icons.payments_rounded),
            const SizedBox(width: 10),
            _HistStat('${DriverStore.instance.driverRating}★', 'Ma note', Icons.star_rounded),
          ]),
        ],
      ),
    );
  }

  // ── FILTER BAR ─────────────────────────────────────────────────────────────
  Widget _buildFilterBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: _filters.map((f) {
          final (id, label) = f;
          final selected = _statusFilter == id;
          return GestureDetector(
            onTap: () {
              if (_statusFilter != id) {
                setState(() => _statusFilter = id);
                _fetchHistory();
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: selected ? AppColors.primary : AppColors.divider),
                boxShadow: selected
                    ? [BoxShadow(color: AppColors.primary.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 2))]
                    : [],
              ),
              child: Center(
                child: Text(label,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  )),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── DATE SEPARATOR ─────────────────────────────────────────────────────────
  Widget _buildDateSeparator(DateTime date, int i) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10, top: i == 0 ? 4 : 20),
      child: Row(children: [
        Text(_dateLabel(date),
          style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: AppColors.divider)),
      ]),
    );
  }

  // ── DELIVERY CARD ──────────────────────────────────────────────────────────
  Widget _buildDeliveryCard(_DeliveryRecord d) {
    final info = _statusInfo(d.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 14, offset: const Offset(0, 4))],
        border: d.status == 'pending_verification'
            ? Border.all(color: const Color(0xFF7C3AED).withOpacity(0.25), width: 1.5)
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Top row: icon + restaurant + fee
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Service icon
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFFE65100), const Color(0xFFE65100).withOpacity(0.7)],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: const Color(0xFFE65100).withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.restaurantName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 3),
              Text(d.deliveryAddress,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.textHint)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('+${d.deliveryFee.toStringAsFixed(0)} DH',
                style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
              Text('sur ${d.totalPrice.toStringAsFixed(0)} DH',
                style: GoogleFonts.inter(fontSize: 10, color: AppColors.textHint)),
            ]),
          ]),

          const SizedBox(height: 10),
          // Bottom row: status + time + client
          Row(children: [
            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: info.bg, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(info.label, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: info.color)),
              ]),
            ),
            const SizedBox(width: 8),
            // Time
            Text(DateFormat('HH:mm').format(d.createdAt),
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
            if (d.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text('· ${d.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
              ),
            ],
            // Verification badge
            if (d.adminVerifiedAt != null)
              Container(
                margin: const EdgeInsets.only(left: 4),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(6)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.verified_rounded, size: 10, color: Color(0xFF15803D)),
                  const SizedBox(width: 3),
                  Text('Vérifié', style: GoogleFonts.inter(fontSize: 9, fontWeight: FontWeight.w700, color: const Color(0xFF15803D))),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }

  // ── GOWASH CARD ────────────────────────────────────────────────────────────
  Widget _buildWashCard(_WashRecord w) {
    final info = _statusInfo(w.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFF3B82F6), const Color(0xFF3B82F6).withOpacity(0.7)],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: const Color(0xFF3B82F6).withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: const Icon(Icons.water_drop_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.packName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 3),
              Text('${w.vehicleType} ${w.brandName != null ? "(${w.brandName})" : ""}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.textHint)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('+${w.price.toStringAsFixed(0)} DH',
                style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ]),
          ]),

          const SizedBox(height: 10),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: info.bg, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(info.label, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: info.color)),
              ]),
            ),
            const SizedBox(width: 8),
            Text('${w.selectedDate} à ${w.selectedTime}',
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
            if (w.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text('· ${w.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  // ── GORIDE CARD ────────────────────────────────────────────────────────────
  Widget _buildRideCard(_RideRecord r) {
    final info = _statusInfo(r.status);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.text.withOpacity(0.04), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFF8B5CF6), const Color(0xFF8B5CF6).withOpacity(0.7)],
                ),
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: const Color(0xFF8B5CF6).withOpacity(0.25), blurRadius: 8, offset: const Offset(0, 3))],
              ),
              child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.motoName ?? 'Moto GoRide',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 3),
              Text('${r.durationQty} ${r.durationType} ${r.motoPlate != null ? "(${r.motoPlate})" : ""}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.textHint)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('+${r.totalPrice.toStringAsFixed(0)} DH',
                style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ]),
          ]),

          const SizedBox(height: 10),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: info.bg, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(info.icon, size: 11, color: info.color),
                const SizedBox(width: 4),
                Text(info.label, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: info.color)),
              ]),
            ),
            const SizedBox(width: 8),
            Text('${r.startDate} à ${r.startTime}',
              style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
            if (r.clientName != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text('· ${r.clientName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 11, color: AppColors.textHint)),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  // ── ERROR ──────────────────────────────────────────────────────────────────
  Widget _buildError() => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 72, height: 72,
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.danger.withOpacity(0.2), blurRadius: 20)],
        ),
        child: const Icon(Icons.wifi_off_rounded, color: AppColors.danger, size: 34),
      ),
      const SizedBox(height: 18),
      Text('Erreur de connexion', style: GoogleFonts.outfit(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
      const SizedBox(height: 6),
      Text(_error ?? '', textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 12, color: AppColors.textSecondary)),
      const SizedBox(height: 20),
      GestureDetector(
        onTap: _fetchHistory,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          decoration: BoxDecoration(gradient: AppColors.gradientPrimary, borderRadius: BorderRadius.circular(14)),
          child: Text('Réessayer', style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      ),
    ]),
  );

  // ── EMPTY ──────────────────────────────────────────────────────────────────
  Widget _buildEmpty(String title, String subtitle, IconData icon) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 80, height: 80,
        decoration: const BoxDecoration(gradient: AppColors.gradientPrimary, shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 38),
      ),
      const SizedBox(height: 20),
      Text(title, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
      const SizedBox(height: 8),
      Text(subtitle, textAlign: TextAlign.center,
        style: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary, height: 1.5)),
    ]),
  );
}

// ── Stat card chip ────────────────────────────────────────────────────────────
class _HistStat extends StatelessWidget {
  final String value, label;
  final IconData icon;
  const _HistStat(this.value, this.label, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(height: 6),
        Text(value, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
        Text(label, style: GoogleFonts.inter(fontSize: 10, color: Colors.white.withOpacity(0.8))),
      ]),
    ),
  );
}
