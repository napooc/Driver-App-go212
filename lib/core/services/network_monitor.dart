import 'dart:async';
import 'package:flutter/services.dart';

/// Immutable snapshot of OS-level network capabilities (API 24+ ConnectivityManager).
///
/// NOTE: [isUsable] requires BOTH an active transport interface AND OS-validated
/// internet reachability (`NET_CAPABILITY_VALIDATED`). A Wi-Fi interface without
/// internet (captive portal / disconnected router) reports `isUsable == false`.
class NetworkSnapshot {
  const NetworkSnapshot({
    required this.hasInterface,
    required this.hasValidatedInternet,
    required this.transport,
  });

  static const NetworkSnapshot offline = NetworkSnapshot(
    hasInterface: false,
    hasValidatedInternet: false,
    transport: 'none',
  );

  static const NetworkSnapshot interfaceOnlyWifi = NetworkSnapshot(
    hasInterface: true,
    hasValidatedInternet: false,
    transport: 'wifi',
  );

  static const NetworkSnapshot wifiUsable = NetworkSnapshot(
    hasInterface: true,
    hasValidatedInternet: true,
    transport: 'wifi',
  );

  static const NetworkSnapshot cellularUsable = NetworkSnapshot(
    hasInterface: true,
    hasValidatedInternet: true,
    transport: 'cellular',
  );

  final bool hasInterface;
  final bool hasValidatedInternet;
  final String transport;

  bool get isUsable => hasInterface && hasValidatedInternet;

  factory NetworkSnapshot.fromMap(Map<Object?, Object?> raw) {
    final hasInterface = raw['hasInterface'] == true;
    final hasValidated = raw['hasValidatedInternet'] == true;
    final transport = (raw['transport']?.toString() ?? 'none').toLowerCase();
    if (!hasInterface || transport == 'none') {
      return NetworkSnapshot.offline;
    }
    return NetworkSnapshot(
      hasInterface: true,
      hasValidatedInternet: hasValidated,
      transport: transport,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NetworkSnapshot &&
      other.hasInterface == hasInterface &&
      other.hasValidatedInternet == hasValidatedInternet &&
      other.transport == transport;

  @override
  int get hashCode => Object.hash(hasInterface, hasValidatedInternet, transport);

  @override
  String toString() =>
      'NetworkSnapshot(iface=$hasInterface, validated=$hasValidatedInternet, transport=$transport)';
}

/// Abstracts Android's real-time `ConnectivityManager.registerDefaultNetworkCallback`.
class NetworkMonitor {
  NetworkMonitor({
    Future<NetworkSnapshot> Function()? readSnapshot,
    Stream<NetworkSnapshot>? updates,
  })  : _readOverride = readSnapshot,
        _updatesOverride = updates;

  static const MethodChannel _methodChannel =
      MethodChannel('com.go212.drivera/network');
  static const EventChannel _eventChannel =
      EventChannel('com.go212.drivera/network_events');

  static final NetworkMonitor instance = NetworkMonitor();

  final Future<NetworkSnapshot> Function()? _readOverride;
  final Stream<NetworkSnapshot>? _updatesOverride;

  Future<NetworkSnapshot> getCurrentStatus() async {
    final override = _readOverride;
    if (override != null) {
      return override();
    }
    try {
      final raw = await _methodChannel
          .invokeMethod<Map<Object?, Object?>>('getStatus')
          .timeout(const Duration(seconds: 2));
      if (raw == null) return NetworkSnapshot.offline;
      return NetworkSnapshot.fromMap(raw);
    } on MissingPluginException {
      // Non-Android / unit test fallback: rely on authenticated backend probe.
      return const NetworkSnapshot(
        hasInterface: true,
        hasValidatedInternet: true,
        transport: 'unknown',
      );
    } catch (_) {
      return NetworkSnapshot.offline;
    }
  }

  Stream<NetworkSnapshot> watch() {
    final override = _updatesOverride;
    if (override != null) return override;

    return _eventChannel.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return NetworkSnapshot.fromMap(event);
      }
      return NetworkSnapshot.offline;
    }).handleError((Object _) {
      // Swallow channel errors cleanly; callers re-verify with backend probe.
    });
  }
}
