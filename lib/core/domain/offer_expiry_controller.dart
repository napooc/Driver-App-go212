import 'dart:async';
import 'package:flutter/foundation.dart';

/// Wall-clock mission offer expiry controller decoupled from Flutter animations
/// and presentation widgets.
///
/// Guarantees a single terminal decision per offer, immune to Android
/// "Remove animations" (`disableAnimations`) and background clock drift.
class OfferExpiryController extends ChangeNotifier {
  OfferExpiryController({
    required Map<String, dynamic> data,
    required this.onAccept,
    required this.onReject,
    this.defaultDuration = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final start = _now();
    deadline = parseServerDeadline(data) ?? start.add(defaultDuration);
    final initial = _ceilSeconds(deadline.difference(start));
    _remainingSeconds = initial;
    totalSeconds = initial > 0 ? initial : 1;
    isPreExpired = initial == 0;
  }

  final VoidCallback onAccept;
  final VoidCallback onReject;
  final Duration defaultDuration;
  final DateTime Function() _now;

  late final DateTime deadline;
  late final int totalSeconds;
  late final bool isPreExpired;

  Timer? _timer;
  late int _remainingSeconds;
  bool _decided = false;
  bool _disposed = false;

  int get remainingSeconds => _remainingSeconds;
  bool get isDecided => _decided;
  bool get isUrgent => _remainingSeconds <= 10;

  /// Fraction remaining in `[0.0, 1.0]`.
  double get progress => (_remainingSeconds / totalSeconds).clamp(0.0, 1.0);

  static final RegExp _epochPattern = RegExp(r'^\d{10}(\d{3})?$');
  static final RegExp _isoWithTzPattern = RegExp(
    r'T.*(Z|[+-]\d\d:?\d\d)$',
    caseSensitive: false,
  );

  /// Extracts an unambiguous absolute deadline from known backend keys.
  static DateTime? parseServerDeadline(Map<String, dynamic> data) {
    for (final key in const [
      'offerExpiresAt',
      'offer_expires_at',
      'expiresAt',
      'expires_at',
    ]) {
      final value = data[key];
      if (value is DateTime) return value;
      final text = value?.toString().trim() ?? '';
      if (text.isEmpty) continue;
      if (_epochPattern.hasMatch(text)) {
        final ms = int.parse(text) * (text.length == 10 ? 1000 : 1);
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      }
      if (_isoWithTzPattern.hasMatch(text)) {
        final parsed = DateTime.tryParse(text);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  static int _ceilSeconds(Duration left) =>
      left.isNegative || left == Duration.zero
          ? 0
          : (left.inMicroseconds + 999999) ~/ 1000000;

  /// Begins scheduling boundary ticks (call after route/widget mount).
  void start() {
    if (_disposed || _decided) return;
    syncNow();
  }

  /// Recomputes remaining time against wall clock (safe on lifecycle resume).
  void syncNow() {
    if (_disposed || _decided) return;
    _timer?.cancel();
    final left = deadline.difference(_now());
    final seconds = _ceilSeconds(left);
    if (seconds == 0) {
      _decide(accept: false);
      return;
    }
    if (seconds != _remainingSeconds) {
      _remainingSeconds = seconds;
      notifyListeners();
    }
    final nextTick = left - Duration(seconds: seconds - 1);
    _timer = Timer(nextTick, syncNow);
  }

  /// Attempts to accept; if the wall clock already passed [deadline], rejects.
  void accept() => _decide(accept: true);

  /// Rejects the offer once and cancels any pending expiry timer.
  void reject() => _decide(accept: false);

  void _decide({required bool accept}) {
    if (_disposed || _decided) return;
    _decided = true;
    _timer?.cancel();
    _timer = null;
    if (accept && _now().isBefore(deadline)) {
      onAccept();
    } else {
      onReject();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
