import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Single shared secure storage instance.
/// CRITICAL: All reads/writes across the app MUST use this instance.
/// Using different FlutterSecureStorage() instances with different AndroidOptions
/// results in different storage backends — tokens written with encryptedSharedPreferences
/// are INVISIBLE to instances without it, causing "Non authentifié" everywhere.
class AppStorage {
  AppStorage._();

  static const FlutterSecureStorage instance = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  // ── Convenience keys ──────────────────────────────────────────────────────
  static const String keyAccessToken  = 'access_token';
  static const String keyRefreshToken = 'refresh_token';
  static const String keySavedPhone   = 'saved_phone';
  static const String keySavedPass    = 'saved_password';
  static const String keySavedRemember = 'saved_remember';

  static Future<String?> getToken()   => instance.read(key: keyAccessToken);
  static Future<String?> getRefresh() => instance.read(key: keyRefreshToken);

  static Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await instance.write(key: keyAccessToken, value: accessToken);
    if (refreshToken != null) {
      await instance.write(key: keyRefreshToken, value: refreshToken);
    }
  }

  static Future<void> clearTokens() async {
    await instance.delete(key: keyAccessToken);
    await instance.delete(key: keyRefreshToken);
  }

  static Future<void> clearAll() async {
    await instance.deleteAll();
  }
}
