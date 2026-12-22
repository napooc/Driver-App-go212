import 'package:driver_app/core/widgets/driver_ui.dart';
import 'dart:convert';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:driver_app/core/constants/app_colors.dart';
import 'package:driver_app/core/config/app_config.dart';
import 'package:intl/intl.dart';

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

class _HistoryScreenState extends State<HistoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _loading = true;
  String? _requestError;
  List<bool> _unavailable = List.filled(3, false);
  String? get _error =>
      _requestError ?? (_unavailable[_tab.index] ? 'Service temporairement indisponible' : null);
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
    setState(() {
      _loading = true;
      _requestError = null;
    });
    try {
      const storage = AppStorage.instance;
      final token = await storage.read(key: 'access_token');
      if (!mounted) return;
      if (token == null) {
        setState(() {
          _requestError = 'Non authentifié';
          _loading = false;
        });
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
      if (!mounted) return;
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
        _deliveries = deliveries..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _washBookings = washBookings..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _rideBookings = rideBookings..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _loading = false;
        _unavailable = [
          goeatRes.statusCode != 200,
          gowashRes.statusCode != 200,
          gorideRes.statusCode != 200
        ];
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _requestError = 'Historique indisponible';
          _loading = false;
        });
      }
    }
  }

  // ── Stats ──────────────────────────────────────────────────────────────────
  int get _totalDeliveries => _deliveries.length + _washBookings.length + _rideBookings.length;
  double get _totalEarned =>
      _deliveries.fold(0.0, (s, d) => s + d.deliveryFee) +
      _washBookings.fold(0.0, (s, w) => s + w.price) +
      _rideBookings.fold(0.0, (s, r) => s + r.totalPrice);

  // ── Date grouping ──────────────────────────────────────────────────────────
  bool _sameDay(DateTime a, DateTime b) => a.day == b.day && a.month == b.month && a.year == b.year;

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    if (_sameDay(d, now)) return "Aujourd'hui";
    if (_sameDay(d, now.subtract(const Duration(days: 1)))) return 'Hier';
    return DateFormat('EEEE d MMMM', 'fr_FR').format(d);
  }

  // ── Status helpers ─────────────────────────────────────────────────────────
  ({String label, Color color, Color bg, IconData icon}) _statusInfo(String status) =>
      switch (status) {
        'delivered' => (
            label: 'Livré',
            color: AppColors.success,
            bg: const Color(0xFFDCFCE7),
            icon: Icons.check_circle_rounded
          ),
        'pending_verification' => (
            label: 'Vérification',
            color: const Color(0xFF166534),
            bg: const Color(0xFFF3E8FF),
            icon: Icons.hourglass_top_rounded
          ),
        'delivering' => (
            label: 'En livraison',
            color: const Color(0xFF92400E),
            bg: const Color(0xFFFFF7ED),
            icon: Icons.navigation_rounded
          ),
        'cancelled' => (
            label: 'Annulé',
            color: AppColors.danger,
            bg: const Color(0xFFFEE2E2),
            icon: Icons.cancel_rounded
          ),
        _ => (
            label: status,
            color: AppColors.textSecondary,
            bg: const Color(0xFFF1F5F9),
            icon: Icons.circle_rounded
          ),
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
              SliverFillRemaining(
                  child: _buildEmpty(
                      'Aucune livraison GoEat',
                      'Votre historique de livraisons\napparaîtra ici',
                      Icons.local_shipping_rounded))
            else if (_tab.index == 1 && _washBookings.isEmpty)
              SliverFillRemaining(
                  child: _buildEmpty('Aucun lavage GoWash',
                      'Votre historique de lavages\napparaîtra ici', Icons.water_drop_rounded))
            else if (_tab.index == 2 && _rideBookings.isEmpty)
              SliverFillRemaining(
                  child: _buildEmpty('Aucune loc GoRide', 'Votre historique GoRide\napparaîtra ici',
                      Icons.two_wheeler_rounded))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      if (_tab.index == 0) {
                        final d = _deliveries[i];
                        final isNewDay =
                            i == 0 || !_sameDay(_deliveries[i - 1].createdAt, d.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(d.createdAt, i),
                            _buildDeliveryCard(d),
                          ],
                        );
                      } else if (_tab.index == 1) {
                        final w = _washBookings[i];
                        final isNewDay =
                            i == 0 || !_sameDay(_washBookings[i - 1].createdAt, w.createdAt);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (isNewDay) _buildDateSeparator(w.createdAt, i),
                            _buildWashCard(w),
                          ],
                        );
                      } else {
                        final r = _rideBookings[i];
                        final isNewDay =
                            i == 0 || !_sameDay(_rideBookings[i - 1].createdAt, r.createdAt);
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
                        ? _deliveries.length
                        : (_tab.index == 1 ? _washBookings.length : _rideBookings.length),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── HEADER ─────────────────────────────────────────────────────────────────
  Widget _buildHeader() => Column(children: [
        PageTitle('Historique', actions: [
          IconButton(
              tooltip: 'Actualiser',
              onPressed: _loading ? null : _fetchHistory,
              icon: const Icon(Icons.refresh))
        ]),
        if (!_loading && _error == null && !_unavailable.contains(true))
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Panel(
                  Row(children: [
                    Metric('Missions', '$_totalDeliveries'),
                    Metric('Gains', dh(_totalEarned))
                  ]),
                  inset: 12))
      ]);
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
                    ? [
                        BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2))
                      ]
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
            style: GoogleFonts.outfit(
                fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: AppColors.divider)),
      ]),
    );
  }

  // ── DELIVERY CARD ──────────────────────────────────────────────────────────
  Widget _buildDeliveryCard(_DeliveryRecord d) => _entry(
      Icons.delivery_dining_outlined,
      d.restaurantName,
      d.deliveryAddress,
      d.deliveryFee,
      d.status,
      DateFormat('HH:mm').format(d.createdAt),
      d.clientName,
      verified: d.adminVerifiedAt != null,
      detail: 'Commande ${dh(d.totalPrice)}');
  Widget _buildWashCard(_WashRecord w) => _entry(
      Icons.water_drop_outlined,
      w.packName,
      [w.vehicleType, if (w.brandName != null) w.brandName].join(' '),
      w.price,
      w.status,
      '${w.selectedDate} ${w.selectedTime}',
      w.clientName);
  Widget _buildRideCard(_RideRecord r) => _entry(
      Icons.two_wheeler,
      r.motoName ?? 'Moto GoRide',
      '${r.durationQty} ${r.durationType} ${r.motoPlate ?? ""}',
      r.totalPrice,
      r.status,
      '${r.startDate} ${r.startTime}',
      r.clientName);
  Widget _entry(IconData icon, String title, String subtitle, num amount, String status,
      String time, String? client,
      {bool verified = false, String? detail}) {
    final info = _statusInfo(status);
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 20, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(dh(amount), style: const TextStyle(fontWeight: FontWeight.w700)))
              ]),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              if (detail != null)
                Text(detail, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                  spacing: 9,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(info.label, tint: info.color),
                    Text(time, style: const TextStyle(fontSize: 12)),
                    if (client != null) Text(client, style: const TextStyle(fontSize: 12)),
                    if (verified)
                      const Icon(Icons.verified_outlined,
                          semanticLabel: 'Vérifié', size: 16, color: AppColors.primary)
                  ])
            ]),
            inset: 13));
  }

  Widget _buildError() => Center(
      child:
          Notice(_error ?? 'Historique indisponible', icon: Icons.cloud_off, retry: _fetchHistory));
  Widget _buildEmpty(String title, String subtitle, IconData icon) =>
      Center(child: Notice('$title\n$subtitle', icon: icon));
}
