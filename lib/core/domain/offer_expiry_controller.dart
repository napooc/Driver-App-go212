import 'dart:async';
import 'package:flutter/foundation.dart';

/// Wall-clock mission offer expiry controller decoupled from Flutter animations
/// and presentation widgets.
///
/// Resolution priority (immune to Android `disableAnimations` and device clock drift):
/// 1. Explicit absolute deadline (`offerExpiresAt`, `offer_expires_at`, `expiresAt`,
///    `expires_at`), clock-skew adjusted whenever `serverNow` / `serverTime` is provided.
/// 2. Explicit server TTL / remaining seconds (`remainingSeconds`, `offerTtlSeconds`,
///    `timeoutSeconds`).
/// 3. Fallback [defaultDuration] (30s).
class OfferExpiryController extends ChangeNotifier {
  OfferExpiryController({
    required Map<String, dynamic> data,
    required this.onAccept,
    required this.onReject,
    this.defaultDuration = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final start = _now().toUtc();
    final rawDeadline = parseServerDeadline(data);
    final serverNow = parseServerNow(data);
    final serverTtl = parseServerTtlSeconds(data);

    if (rawDeadline != null) {
      if (serverNow != null) {
        final skew = serverNow.toUtc().difference(start);
        deadline = rawDeadline.toUtc().subtract(skew);
      } else {
        deadline = rawDeadline.toUtc();
      }
    } else if (serverTtl != null) {
      deadline =
          serverTtl <= 0 ? start : start.add(Duration(seconds: serverTtl));
    } else {
      deadline = start.add(defaultDuration);
    }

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

  static DateTime? _parseTimestampValue(dynamic value) {
    if (value is DateTime) return value.toUtc();
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    if (_epochPattern.hasMatch(text)) {
      final ms = int.parse(text) * (text.length == 10 ? 1000 : 1);
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (_isoWithTzPattern.hasMatch(text)) {
      return DateTime.tryParse(text)?.toUtc();
    }
    return null;
  }

  /// Extracts an unambiguous absolute deadline from known backend keys.
  static DateTime? parseServerDeadline(Map<String, dynamic> data) {
    for (final key in const [
      'offerExpiresAt',
      'offer_expires_at',
      'expiresAt',
      'expires_at',
    ]) {
      final parsed = _parseTimestampValue(data[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  /// Extracts server reference clock timestamp for device clock-skew correction.
  static DateTime? parseServerNow(Map<String, dynamic> data) {
    for (final key in const [
      'serverNow',
      'server_now',
      'serverTime',
      'server_time',
    ]) {
      final parsed = _parseTimestampValue(data[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  /// Extracts an explicit server-provided TTL / remaining duration in seconds.
  static int? parseServerTtlSeconds(Map<String, dynamic> data) {
    for (final key in const [
      'remainingSeconds',
      'remaining_seconds',
      'offerTtlSeconds',
      'offer_ttl_seconds',
      'timeoutSeconds',
      'timeout_seconds',
    ]) {
      final value = data[key];
      if (value == null) continue;
      if (value is int) return value >= 0 ? value : 0;
      if (value is num) return value >= 0 ? value.ceil() : 0;
      final parsed = num.tryParse(value.toString().trim());
      if (parsed != null) return parsed >= 0 ? parsed.ceil() : 0;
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

  /// Recomputes remaining time against UTC wall clock (safe on lifecycle resume).
  void syncNow() {
    if (_disposed || _decided) return;
    _timer?.cancel();
    final left = deadline.toUtc().difference(_now().toUtc());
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
    if (accept && _now().toUtc().isBefore(deadline.toUtc())) {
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
