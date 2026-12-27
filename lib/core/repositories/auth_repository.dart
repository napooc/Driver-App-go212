import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/driver_session.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/geocoding_service.dart';
import 'package:driver_app/core/state/driver_availability_controller.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:flutter/foundation.dart';

/// UI-agnostic authentication, session restore, FCM binding, account isolation,
/// and logout service.
class AuthRepository {
  AuthRepository({
    DriverApiClient? apiClient,
    TokenStorage? tokenStorage,
    DriverStore? driverStore,
    MissionOfferCoordinator? offerCoordinator,
    VoidCallback? disconnectSocket,
    Future<void> Function({required String reason})? notifyOffline,
    VoidCallback? clearGeocodingCache,
    Future<void> Function({required String driverId, required bool persistedOnShift})?
        onSessionRestored,
    VoidCallback? onAvailabilityLogout,
    this._readFcmToken,
    this._deleteFcmDeviceToken,
    this._stopBackgroundWork,
    this._stopLocationTracking,
    this._clearLocalNotifications,
    this._clearPendingOffers,
    DateTime Function()? now,
  })  : _api = apiClient ?? DriverApiClient.instance,
        _storage = tokenStorage ?? AppStorage.tokens,
        _store = driverStore ?? DriverStore.instance,
        _offers = offerCoordinator ?? MissionOfferCoordinator.instance,
        _disconnectSocket =
            disconnectSocket ?? DriverSocketService.instance.disconnect,
        _notifyOffline =
            notifyOffline ?? DriverSocketService.instance.notifyExplicitOffline,
        _clearGeocodingCache =
            clearGeocodingCache ?? GeocodingService.instance.clearCache,
        _onSessionRestored = onSessionRestored ??
            ((
                {required String driverId, required bool persistedOnShift}) =>
                DriverAvailabilityController.instance
                    .restoreAuthenticatedSession(
                      driverId: driverId,
                      persistedOnShift: persistedOnShift,
                    )),
        _onAvailabilityLogout = onAvailabilityLogout ??
            DriverAvailabilityController.instance.handleLogout,
        _now = now ?? DateTime.now;

  static final AuthRepository instance = AuthRepository();

  final DriverApiClient _api;
  final TokenStorage _storage;
  final DriverStore _store;
  final MissionOfferCoordinator _offers;
  final VoidCallback _disconnectSocket;
  final Future<void> Function({required String reason}) _notifyOffline;
  final VoidCallback _clearGeocodingCache;
  final Future<void> Function(
      {required String driverId, required bool persistedOnShift}) _onSessionRestored;
  final VoidCallback _onAvailabilityLogout;
  Future<String?> Function()? _readFcmToken;
  Future<void> Function()? _deleteFcmDeviceToken;
  Future<void> Function()? _stopBackgroundWork;
  Future<void> Function()? _stopLocationTracking;
  Future<void> Function()? _clearLocalNotifications;
  VoidCallback? _clearPendingOffers;
  final DateTime Function() _now;

  /// Platform hooks registered once at app startup (keeps repository UI-free).
  void configurePlatformHooks({
    Future<String?> Function()? readFcmToken,
    Future<void> Function()? deleteFcmDeviceToken,
    Future<void> Function()? stopBackgroundWork,
    Future<void> Function()? stopLocationTracking,
    Future<void> Function()? clearLocalNotifications,
    VoidCallback? clearPendingOffers,
  }) {
    _readFcmToken = readFcmToken;
    _deleteFcmDeviceToken = deleteFcmDeviceToken;
    _stopBackgroundWork = stopBackgroundWork;
    _stopLocationTracking = stopLocationTracking;
    _clearLocalNotifications = clearLocalNotifications;
    _clearPendingOffers = clearPendingOffers;
  }

  Future<void> _resetLocalDriverState() async {
    _api.invalidateSession();

    try {
      await _stopBackgroundWork?.call();
    } catch (_) {}

    try {
      await _stopLocationTracking?.call();
    } catch (_) {}

    _disconnectSocket();
    _clearGeocodingCache();
    _offers.dismissActiveOffer();
    _offers.clearAll();
    _clearPendingOffers?.call();

    try {
      await _clearLocalNotifications?.call();
    } catch (_) {}

    _onAvailabilityLogout();
    _store.clear();

    await _storage.delete(AppStorage.keyShownBookingIds);
    await _storage.delete(AppStorage.keyDutyOnline);
    await _storage.delete(AppStorage.keyActiveDriverId);
    await _storage.delete(AppStorage.keySavedPass);
  }

  /// Loads only the remembered phone number (never reads or fills a password).
  Future<({String? phone, bool remember})> loadSavedPhone() async {
    try {
      final savedPhone = await _storage.read(AppStorage.keySavedPhone);
      final savedRemember = await _storage.read(AppStorage.keySavedRemember);
      final remember = savedRemember != 'false';
      // Opportunistically scrub legacy plaintext password entries.
      await _storage.delete(AppStorage.keySavedPass);
      return (phone: remember ? savedPhone : null, remember: remember);
    } catch (_) {
      return (phone: null, remember: true);
    }
  }

  /// Authenticates driver credentials, wipes any previous driver's local state,
  /// and persists tokens securely.
  ///
  /// Never writes plaintext passwords to storage.
  Future<AuthLoginResult> login({
    required String phone,
    required String password,
    required bool rememberPhone,
  }) async {
    try {
      final res = await _api.post(
        '/api/v1/auth/driver/login',
        authenticated: false,
        body: {'phone': phone.trim(), 'password': password},
        timeout: const Duration(seconds: 10),
      );

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map ? decoded['data'] : null;
        if (data is! Map) {
          return const AuthLoginResult(
            success: false,
            errorMessage: 'Réponse invalide du serveur.',
          );
        }

        final accessToken = data['access_token']?.toString() ?? '';
        final refreshToken = data['refresh_token']?.toString();
        if (accessToken.isEmpty) {
          return const AuthLoginResult(
            success: false,
            errorMessage: 'Jeton d\'authentification manquant.',
          );
        }

        final user = data['user'] is Map ? data['user'] as Map : const {};
        final profile = DriverProfile(
          id: user['id']?.toString() ?? '',
          name: user['name']?.toString() ?? 'Driver GO212',
          phone: user['phone']?.toString() ?? phone.trim(),
          email: user['email']?.toString(),
        );

        // Full isolation wipe BEFORE installing the newly authenticated driver.
        await _resetLocalDriverState();

        await _storage.saveTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
        );
        if (profile.id.isNotEmpty) {
          await _storage.write(AppStorage.keyActiveDriverId, profile.id);
        }
        // Authentication alone NEVER starts a working shift or GPS tracking.
        await _storage.write(AppStorage.keyDutyOnline, 'false');

        if (rememberPhone) {
          await _storage.write(AppStorage.keySavedPhone, phone.trim());
          await _storage.write(AppStorage.keySavedRemember, 'true');
        } else {
          await _storage.delete(AppStorage.keySavedPhone);
          await _storage.write(AppStorage.keySavedRemember, 'false');
        }

        _store.setDriverInfo(
          id: profile.id,
          name: profile.name,
          phone: profile.phone,
          email: profile.email,
        );
        await _onSessionRestored(
          driverId: profile.id,
          persistedOnShift: false,
        );

        // Bind FCM token to this newly authenticated driver (non-blocking).
        unawaited(registerCurrentFcmToken());

        return AuthLoginResult(success: true, profile: profile);
      }

      String msg = 'Erreur de connexion';
      try {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['message'] is String) {
          msg = decoded['message'] as String;
        }
      } catch (_) {}
      return AuthLoginResult(success: false, errorMessage: msg);
    } catch (e) {
      return AuthLoginResult(
        success: false,
        errorMessage: _friendlyNetworkError(e),
      );
    }
  }

  /// Restores an existing driver session on cold start.
  ///
  /// Enforces per-driver state isolation when [AppStorage.keyActiveDriverId]
  /// differs from the restored JWT subject, and syncs persisted duty status.
  Future<SessionRestoreOutcome> restoreSession() async {
    try {
      String? token;
      for (var i = 0; i < 3; i++) {
        try {
          token = await _storage.getAccessToken();
          break;
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }

      if (token == null || token.isEmpty) {
        return SessionRestoreOutcome.unauthenticated;
      }

      final claims = JwtDecoder.parseClaims(token);
      if (claims == null || claims.subject.isEmpty) {
        await _storage.delete(AppStorage.keyAccessToken);
        return SessionRestoreOutcome.unauthenticated;
      }

      if (claims.role != 'driver') {
        return SessionRestoreOutcome.unauthenticated;
      }

      if (claims.isExpiredAt(_now())) {
        final refresh = await _storage.getRefreshToken();
        if (refresh == null || refresh.isEmpty) {
          await _storage.delete(AppStorage.keyAccessToken);
          return SessionRestoreOutcome.unauthenticated;
        }
        final refreshed = await _api.refreshSession();
        if (!refreshed) {
          // Only treat as logged-out if refreshSession explicitly cleared tokens.
          final remainingToken = await _storage.getAccessToken();
          if (remainingToken == null || remainingToken.isEmpty) {
            return SessionRestoreOutcome.unauthenticated;
          }
        }
      }

      // Re-read potentially refreshed claims to stay in sync.
      final activeToken = await _storage.getAccessToken();
      final activeClaims =
          activeToken != null ? JwtDecoder.parseClaims(activeToken) : claims;
      final resolved = activeClaims ?? claims;

      final savedActiveId = await _storage.read(AppStorage.keyActiveDriverId);
      if (savedActiveId != null &&
          savedActiveId.isNotEmpty &&
          savedActiveId != resolved.subject) {
        _offers.clearAll();
        _store.clear();
        await _storage.delete(AppStorage.keyShownBookingIds);
      }
      await _storage.write(AppStorage.keyActiveDriverId, resolved.subject);

      final savedDuty = await _storage.read(AppStorage.keyDutyOnline);
      _store.setDriverInfo(
        id: resolved.subject,
        name: resolved.name.isNotEmpty ? resolved.name : 'Driver GO212',
        phone: resolved.phone,
      );
      // NEVER restore ONLINE directly from persisted storage!
      // Only pass shift intent to DriverAvailabilityController for server validation.
      await _onSessionRestored(
        driverId: resolved.subject,
        persistedOnShift: savedDuty == 'true',
      );

      return SessionRestoreOutcome.authenticated;
    } catch (_) {
      try {
        final fallback = await _storage.getAccessToken();
        if (fallback != null && fallback.isNotEmpty) {
          final claims = JwtDecoder.parseClaims(fallback);
          if (claims != null &&
              claims.role == 'driver' &&
              claims.subject.isNotEmpty) {
            final savedDuty = await _storage.read(AppStorage.keyDutyOnline);
            _store.setDriverInfo(
              id: claims.subject,
              name: claims.name.isNotEmpty ? claims.name : 'Driver GO212',
              phone: claims.phone,
            );
            await _onSessionRestored(
              driverId: claims.subject,
              persistedOnShift: savedDuty == 'true',
            );
            return SessionRestoreOutcome.authenticated;
          }
        }
      } catch (_) {}
      return SessionRestoreOutcome.unauthenticated;
    }
  }

  /// Registers the current device FCM token ONLY when authenticated.
  ///
  /// Prevents overwriting backend token ownership with `'anonymous'`.
  Future<void> registerCurrentFcmToken() async {
    final reader = _readFcmToken;
    if (reader == null) return;
    final token = await reader();
    if (token == null || token.isEmpty) return;
    await registerFcmToken(token);
  }

  Future<void> registerFcmToken(String fcmToken) async {
    try {
      final accessToken = await _storage.getAccessToken();
      if (accessToken == null || accessToken.isEmpty) return;

      final claims = JwtDecoder.parseClaims(accessToken);
      if (claims == null || claims.subject.isEmpty) return;

      await _api.post(
        '/api/v1/notifications/register-token',
        timeout: const Duration(seconds: 8),
        body: {
          'token': fcmToken,
          'user_id': claims.subject,
          'platform': 'android',
          'app': 'driver',
        },
      );
      if (kDebugMode) {
        debugPrint('✅ Driver FCM token registered for user: ${claims.subject}');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ Driver FCM token registration failed: $e');
      }
    }
  }

  Future<void> unregisterFcmToken(String fcmToken) async {
    try {
      await _api.delete(
        '/api/v1/notifications/unregister-token',
        timeout: const Duration(seconds: 5),
        body: {'token': fcmToken},
      );
    } catch (_) {}
  }

  /// Performs a complete logout: unregisters FCM while JWT is valid, revokes
  /// backend session, rotates/deletes local FCM token, stops FGS/WorkManager/
  /// GPS/socket, clears notifications/offers/caches/store/tokens.
  Future<void> logout({bool callBackend = true}) async {
    if (callBackend) {
      final token = await _storage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        // 0. Best-effort immediate offline signal while JWT is still valid.
        try {
          await _notifyOffline(reason: 'logout');
        } catch (_) {}

        // 1. Unregister FCM BEFORE revoking the backend session.
        final reader = _readFcmToken;
        if (reader != null) {
          try {
            final fcm = await reader();
            if (fcm != null && fcm.isNotEmpty) {
              await unregisterFcmToken(fcm);
            }
          } catch (_) {}
        }

        // 2. Revoke server-side refresh session.
        try {
          await _api.post(
            '/api/v1/auth/logout',
            timeout: const Duration(seconds: 5),
          );
        } catch (_) {}
      }
    }

    // 3. Best-effort local FCM token deletion so previous driver pushes stop.
    try {
      await _deleteFcmDeviceToken?.call();
    } catch (_) {}

    // 4. Stop all active services, invalidate in-flight refresh, wipe local state.
    await _resetLocalDriverState();

    // 5. Clear stored JWT credentials last.
    await _storage.clearTokens();
  }

  static String _friendlyNetworkError(Object e) {
    final msg = e.toString();
    if (msg.contains('Failed host lookup') ||
        msg.contains('No address associated') ||
        msg.contains('SocketException')) {
      return 'Pas de connexion internet. Activez le WiFi ou les données mobiles.';
    }
    if (msg.contains('TimeoutException') || msg.contains('timed out')) {
      return 'Le serveur met trop de temps à répondre. Réessayez.';
    }
    if (msg.contains('Connection refused') ||
        msg.contains('Connection reset')) {
      return 'Serveur indisponible. Réessayez dans quelques instants.';
    }
    return 'Erreur de réseau. Vérifiez votre connexion internet.';
  }
}
