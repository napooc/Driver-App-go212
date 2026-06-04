import 'package:flutter/foundation.dart';

/// Central API configuration for GO212 Driver App
/// - On web: always use production API
/// - On real device (debug OR release): always use production API
/// - localhost only works on emulators, not physical devices
class AppConfig {
  AppConfig._();

  /// Base URL for all API calls.
  /// Always points to production — localhost won't work on real devices.
  static String get baseUrl => 'https://api.api-go212.online';

  /// Socket server URL
  static String get socketUrl => 'https://api.api-go212.online';

  /// Returns true if running on web
  static bool get isWeb => kIsWeb;
}
