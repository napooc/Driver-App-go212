import 'dart:async';

import 'package:flutter/material.dart';

import 'driver_ui.dart';

/// A single decision per displayed offer, independent of Flutter's ticker speed.
class OfferCountdown extends StatefulWidget {
  const OfferCountdown({
    super.key,
    required this.data,
    required this.accept,
    required this.reject,
    this.food = false,
    this.now = DateTime.now,
  });

  final Map<String, dynamic> data;
  final VoidCallback accept, reject;
  final bool food;
  final DateTime Function() now;

  @override
  State<OfferCountdown> createState() => _OfferCountdownState();
}

class _OfferCountdownState extends State<OfferCountdown>
    with WidgetsBindingObserver {
  Timer? _timer;
  late final DateTime _deadline;
  late final int _total;
  late int _remaining;
  bool _decided = false;

  // Only absolute timestamps are unambiguous across device time zones.
  DateTime? _serverDeadline() {
    for (final key in const [
      'offerExpiresAt',
      'offer_expires_at',
      'expiresAt',
      'expires_at'
    ]) {
      final value = widget.data[key];
      if (value is DateTime) return value;
      final text = value?.toString().trim() ?? '';
      if (RegExp(r'^\d{10}(\d{3})?$').hasMatch(text)) {
        return DateTime.fromMillisecondsSinceEpoch(
            int.parse(text) * (text.length == 10 ? 1000 : 1),
            isUtc: true);
      }
      if (RegExp(r'T.*(Z|[+-]\d\d:?\d\d)$', caseSensitive: false)
          .hasMatch(text)) {
        final parsed = DateTime.tryParse(text);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final start = widget.now();
    _deadline = _serverDeadline() ?? start.add(const Duration(seconds: 30));
    _remaining = _seconds(_deadline.difference(start));
    _total = _remaining > 0 ? _remaining : 1;
    if (_remaining == 0) {
      // Navigation must wait until the route has finished building.
      WidgetsBinding.instance.addPostFrameCallback((_) => _decide(false));
    } else {
      _refresh();
    }
  }

  int _seconds(Duration left) =>
      left.isNegative ? 0 : (left.inMicroseconds + 999999) ~/ 1000000;

  void _refresh() {
    if (!mounted || _decided) return;
    _timer?.cancel();
    final left = _deadline.difference(widget.now());
    final seconds = _seconds(left);
    if (seconds == 0) {
      _decide(false);
      return;
    }
    if (seconds != _remaining) setState(() => _remaining = seconds);
    // Schedule the next second boundary, even after a delayed wakeup.
    _timer = Timer(left - Duration(seconds: seconds - 1), _refresh);
  }

  void _decide(bool accept) {
    if (!mounted || _decided) return;
    _decided = true;
    _timer?.cancel();
    if (ModalRoute.of(context)?.isActive == false) return;
    if (accept && widget.now().isBefore(_deadline)) {
      widget.accept();
    } else {
      widget.reject();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MissionOffer(
        data: widget.data,
        food: widget.food,
        remaining: _remaining,
        totalSeconds: _total,
        accept: () => _decide(true),
        reject: () => _decide(false),
      );
}
