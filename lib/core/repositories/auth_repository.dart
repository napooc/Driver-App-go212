import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/data/driver_store.dart';
import 'package:driver_app/core/domain/driver_session.dart';
import 'package:driver_app/core/domain/jwt_decoder.dart';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:driver_app/core/services/driver_socket_service.dart';
import 'package:driver_app/core/services/geocoding_service.dart';
import 'package:driver_app/core/state/mission_offer_coordinator.dart';
import 'package:flutter/foundation.dart';

/// UI-agnostic authentication, session restore, FCM binding, and logout service.
class AuthRepository {
  AuthRepository({
    DriverApiClient? apiClient,
    TokenStorage? tokenStorage,
    DriverStore? driverStore,
    VoidCallback? disconnectSocket,
    VoidCallback? clearGeocodingCache,
    Future<String?> Function()? readFcmToken,
    Future<void> Function()? stopBackgroundWork,
    DateTime Function()? now,
  })  : _api = apiClient ?? DriverApiClient.instance,
        _storage = tokenStorage ?? AppStorage.tokens,
        _store = driverStore ?? DriverStore.instance,
        _disconnectSocket =
            disconnectSocket ?? DriverSocketService.instance.disconnect,
        _clearGeocodingCache =
            clearGeocodingCache ?? GeocodingService.instance.clearCache,
        _readFcmToken = readFcmToken,
        _stopBackgroundWork = stopBackgroundWork,
        _now = now ?? DateTime.now;

  static final AuthRepository instance = AuthRepository();

  final DriverApiClient _api;
  final TokenStorage _storage;
  final DriverStore _store;
  final VoidCallback _disconnectSocket;
  final VoidCallback _clearGeocodingCache;
  Future<String?> Function()? _readFcmToken;
  Future<void> Function()? _stopBackgroundWork;
  final DateTime Function() _now;

  /// Platform hooks registered once at app startup (keeps repository UI-free).
  void configurePlatformHooks({
    Future<String?> Function()? readFcmToken,
    Future<void> Function()? stopBackgroundWork,
  }) {
    _readFcmToken = readFcmToken;
    _stopBackgroundWork = stopBackgroundWork;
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

  /// Authenticates driver credentials and stores tokens securely.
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

        await _storage.saveTokens(
          accessToken: accessToken,
          refreshToken: refreshToken,
        );

        // Always scrub any legacy plaintext password from previous app builds.
        await _storage.delete(AppStorage.keySavedPass);
        if (rememberPhone) {
          await _storage.write(AppStorage.keySavedPhone, phone.trim());
          await _storage.write(AppStorage.keySavedRemember, 'true');
        } else {
          await _storage.delete(AppStorage.keySavedPhone);
          await _storage.write(AppStorage.keySavedRemember, 'false');
        }

        final user = data['user'] is Map ? data['user'] as Map : const {};
        final profile = DriverProfile(
          id: user['id']?.toString() ?? '',
          name: user['name']?.toString() ?? 'Driver GO212',
          phone: user['phone']?.toString() ?? phone.trim(),
          email: user['email']?.toString(),
        );
        _store.setDriverInfo(
          id: profile.id,
          name: profile.name,
          phone: profile.phone,
          email: profile.email,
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
  /// Retries Android Keystore reads up to 3 times on first boot unlock and
  /// never logs out a driver on transient offline/5xx errors.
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

      _store.setDriverInfo(
        id: resolved.subject,
        name: resolved.name.isNotEmpty ? resolved.name : 'Driver GO212',
        phone: resolved.phone,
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
            _store.setDriverInfo(
              id: claims.subject,
              name: claims.name.isNotEmpty ? claims.name : 'Driver GO212',
              phone: claims.phone,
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

  /// Performs a complete logout: server session revocation, FCM unregister,
  /// background service stop, socket disconnect, store/cache/token wipe.
  Future<void> logout({bool callBackend = true}) async {
    if (callBackend) {
      final token = await _storage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        try {
          await _api.post(
            '/api/v1/auth/logout',
            timeout: const Duration(seconds: 5),
          );
        } catch (_) {}

        final reader = _readFcmToken;
        if (reader != null) {
          try {
            final fcm = await reader();
            if (fcm != null && fcm.isNotEmpty) {
              await unregisterFcmToken(fcm);
            }
          } catch (_) {}
        }
      }
    }

    try {
      await _stopBackgroundWork?.call();
    } catch (_) {}

    _disconnectSocket();
    _clearGeocodingCache();
    MissionOfferCoordinator.instance.clearAll();
    _store.clear();

    await _storage.clearTokens();
    await _storage.delete(AppStorage.keySavedPass);
    await _storage.delete(AppStorage.keyShownBookingIds);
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
