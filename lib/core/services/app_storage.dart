import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstract storage contract so networking/auth/repositories stay unit-testable
/// without platform channels.
abstract class TokenStorage {
  const TokenStorage();

  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  Future<String?> getAccessToken() => read(AppStorage.keyAccessToken);
  Future<String?> getRefreshToken() => read(AppStorage.keyRefreshToken);

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await write(AppStorage.keyAccessToken, accessToken);
    if (refreshToken != null) {
      await write(AppStorage.keyRefreshToken, refreshToken);
    }
  }

  Future<void> clearTokens() async {
    await delete(AppStorage.keyAccessToken);
    await delete(AppStorage.keyRefreshToken);
  }
}

/// Default [TokenStorage] backed by [AppStorage.instance].
class SecureTokenStorage extends TokenStorage {
  const SecureTokenStorage();

  @override
  Future<String?> read(String key) => AppStorage.instance.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      AppStorage.instance.write(key: key, value: value);

  @override
  Future<void> delete(String key) => AppStorage.instance.delete(key: key);
}

/// Single shared secure storage instance.
/// CRITICAL: All reads/writes across the app MUST use this instance.
/// Using different FlutterSecureStorage() instances with different AndroidOptions
/// results in different storage backends — tokens written with encryptedSharedPreferences
/// are INVISIBLE to instances without it, causing "Non authentifié" everywhere.
class AppStorage {
  AppStorage._();

  /// Bridge configuration for `flutter_secure_storage` v10.3.4:
  /// - Automatically migrates existing v9 `encryptedSharedPreferences: true`
  ///   entries to RSA-OAEP + AES-GCM on first read (`migrateOnAlgorithmChange`).
  /// - Crash-resistant migration enabled (`migrateWithBackup: true`).
  /// - Disables automatic wipe on transient Keystore errors (`resetOnError: false`).
  /// - Ship at least one production release on v10 before upgrading to v11
  ///   (v11 removes legacy `EncryptedSharedPreferences` decryption entirely).
  static const AndroidOptions androidOptions = AndroidOptions(
    migrateOnAlgorithmChange: true,
    migrateWithBackup: true,
    resetOnError: false,
  );

  static const FlutterSecureStorage instance = FlutterSecureStorage(
    aOptions: androidOptions,
  );

  static const TokenStorage tokens = SecureTokenStorage();

  // ── Convenience keys ──────────────────────────────────────────────────────
  static const String keyAccessToken = 'access_token';
  static const String keyRefreshToken = 'refresh_token';
  static const String keySavedPhone = 'saved_phone';

  /// Legacy plaintext password key — NEVER write to this key.
  /// Retained solely so login/logout can scrub old entries from devices.
  static const String keySavedPass = 'saved_password';
  static const String keySavedRemember = 'saved_remember';
  static const String keyShownBookingIds = 'shown_booking_ids';
  static const String keyDutyOnline = 'driver_duty_online';
  static const String keyActiveDriverId = 'active_driver_id';
  static const String keyPresenceSessionId = 'driver_presence_session_id';
  static const String keyLeaseExpiresAt = 'driver_lease_expires_at';

  static Future<String?> getToken() => instance.read(key: keyAccessToken);
  static Future<String?> getRefresh() => instance.read(key: keyRefreshToken);

  static Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) =>
      tokens.saveTokens(accessToken: accessToken, refreshToken: refreshToken);

  static Future<void> clearTokens() => tokens.clearTokens();

  static Future<void> deleteLegacySavedPassword() =>
      instance.delete(key: keySavedPass);

  static Future<void> clearAll() => instance.deleteAll();
}
