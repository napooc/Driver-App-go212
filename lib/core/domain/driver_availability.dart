import 'package:driver_app/core/domain/location_freshness.dart';

/// Driver's intentional working shift state (independent from connectivity!).
enum DriverShiftState {
  offShift,
  onShift,
}

/// Actual OS-level network reachability (never treats interface alone as internet).
enum DriverNetworkState {
  unknown,
  offline,
  interfaceOnly,
  usable,
}

/// Authenticated GO212 backend reachability confirmed via real HTTP/API calls.
enum BackendReachabilityState {
  unknown,
  verifying,
  confirmed,
  unstable,
  unreachable,
  unauthorized,
}

/// Transport state of Socket.IO (never sufficient on its own to declare ONLINE).
enum DriverSocketState {
  disconnected,
  connecting,
  connected,
}

/// Non-interactive real-time status displayed to the driver in French.
enum DriverDisplayStatus {
  offShift,
  offline,
  verifying,
  unstable,
  onMission,
  online,
}

/// Single immutable source of truth separating shift intent, OS connectivity,
/// backend confirmation, socket transport, GPS availability, and mission eligibility.
class DriverAvailabilityState {
  const DriverAvailabilityState({
    required this.authenticated,
    this.driverId,
    required this.shiftState,
    required this.networkState,
    required this.backendState,
    required this.socketState,
    required this.serverConfirmedOnline,
    required this.gpsAvailability,
    required this.hasActiveMission,
    required this.verifying,
    this.lastConfirmedAt,
    this.presenceSessionId,
    this.unstableAt,
    this.leaseExpiresAt,
    this.presenceMode,
    this.presenceUnsupported = false,
    this.statusMessage,
  });

  factory DriverAvailabilityState.initial() => const DriverAvailabilityState(
        authenticated: false,
        driverId: null,
        shiftState: DriverShiftState.offShift,
        networkState: DriverNetworkState.unknown,
        backendState: BackendReachabilityState.unknown,
        socketState: DriverSocketState.disconnected,
        serverConfirmedOnline: false,
        gpsAvailability: DriverGpsAvailability.unavailable,
        hasActiveMission: false,
        verifying: false,
        lastConfirmedAt: null,
        presenceSessionId: null,
        unstableAt: null,
        leaseExpiresAt: null,
        presenceMode: null,
        presenceUnsupported: false,
        statusMessage: null,
      );

  final bool authenticated;
  final String? driverId;
  final DriverShiftState shiftState;
  final DriverNetworkState networkState;
  final BackendReachabilityState backendState;
  final DriverSocketState socketState;
  final bool serverConfirmedOnline;
  final DriverGpsAvailability gpsAvailability;
  final bool hasActiveMission;
  final bool verifying;
  final DateTime? lastConfirmedAt;
  final String? presenceSessionId;
  final DateTime? unstableAt;
  final DateTime? leaseExpiresAt;
  final String? presenceMode;
  final bool presenceUnsupported;
  final String? statusMessage;

  bool get isOffline =>
      networkState == DriverNetworkState.offline ||
      networkState == DriverNetworkState.interfaceOnly ||
      backendState == BackendReachabilityState.unreachable;

  /// True ONLY when authenticated + on shift + usable OS internet + backend confirmed.
  bool get isEffectivelyOnline =>
      authenticated &&
      shiftState == DriverShiftState.onShift &&
      networkState == DriverNetworkState.usable &&
      backendState == BackendReachabilityState.confirmed &&
      serverConfirmedOnline;

  /// Dispatch/acceptance eligibility mirrors confirmed online availability.
  bool get isEligibleForMissions => isEffectivelyOnline && !verifying;

  /// Priority-ordered automatic presence indicator (zero manual override).
  DriverDisplayStatus get displayStatus {
    if (isOffline) return DriverDisplayStatus.offline;
    if (verifying || backendState == BackendReachabilityState.verifying) {
      return DriverDisplayStatus.verifying;
    }
    if (!authenticated || shiftState == DriverShiftState.offShift) {
      return DriverDisplayStatus.offShift;
    }
    if (backendState == BackendReachabilityState.unstable) {
      return DriverDisplayStatus.unstable;
    }
    if (isEffectivelyOnline && hasActiveMission) {
      return DriverDisplayStatus.onMission;
    }
    if (isEffectivelyOnline) {
      return DriverDisplayStatus.online;
    }
    return DriverDisplayStatus.offline;
  }

  /// Exact French non-interactive presence label.
  String get displayLabel => switch (displayStatus) {
        DriverDisplayStatus.online => 'En ligne',
        DriverDisplayStatus.onMission => 'En mission',
        DriverDisplayStatus.verifying => 'Connexion en cours',
        DriverDisplayStatus.unstable => 'Connexion instable',
        DriverDisplayStatus.offline => 'Hors connexion',
        DriverDisplayStatus.offShift => 'Hors service',
      };

  /// Independent GPS availability badge (never alters network/presence status).
  String? get gpsWarningLabel => switch (gpsAvailability) {
        DriverGpsAvailability.available => null,
        DriverGpsAvailability.disabled => 'GPS désactivé',
        DriverGpsAvailability.permissionDenied => 'Permission GPS refusée',
        DriverGpsAvailability.unavailable =>
          shiftState == DriverShiftState.onShift ? 'GPS indisponible' : null,
      };

  DriverAvailabilityState copyWith({
    bool? authenticated,
    Object? driverId = _sentinel,
    DriverShiftState? shiftState,
    DriverNetworkState? networkState,
    BackendReachabilityState? backendState,
    DriverSocketState? socketState,
    bool? serverConfirmedOnline,
    DriverGpsAvailability? gpsAvailability,
    bool? hasActiveMission,
    bool? verifying,
    Object? lastConfirmedAt = _sentinel,
    Object? presenceSessionId = _sentinel,
    Object? unstableAt = _sentinel,
    Object? leaseExpiresAt = _sentinel,
    Object? presenceMode = _sentinel,
    bool? presenceUnsupported,
    Object? statusMessage = _sentinel,
  }) =>
      DriverAvailabilityState(
        authenticated: authenticated ?? this.authenticated,
        driverId: identical(driverId, _sentinel)
            ? this.driverId
            : driverId as String?,
        shiftState: shiftState ?? this.shiftState,
        networkState: networkState ?? this.networkState,
        backendState: backendState ?? this.backendState,
        socketState: socketState ?? this.socketState,
        serverConfirmedOnline:
            serverConfirmedOnline ?? this.serverConfirmedOnline,
        gpsAvailability: gpsAvailability ?? this.gpsAvailability,
        hasActiveMission: hasActiveMission ?? this.hasActiveMission,
        verifying: verifying ?? this.verifying,
        lastConfirmedAt: identical(lastConfirmedAt, _sentinel)
            ? this.lastConfirmedAt
            : lastConfirmedAt as DateTime?,
        presenceSessionId: identical(presenceSessionId, _sentinel)
            ? this.presenceSessionId
            : presenceSessionId as String?,
        unstableAt: identical(unstableAt, _sentinel)
            ? this.unstableAt
            : unstableAt as DateTime?,
        leaseExpiresAt: identical(leaseExpiresAt, _sentinel)
            ? this.leaseExpiresAt
            : leaseExpiresAt as DateTime?,
        presenceMode: identical(presenceMode, _sentinel)
            ? this.presenceMode
            : presenceMode as String?,
        presenceUnsupported: presenceUnsupported ?? this.presenceUnsupported,
        statusMessage: identical(statusMessage, _sentinel)
            ? this.statusMessage
            : statusMessage as String?,
      );
}

const Object _sentinel = Object();
