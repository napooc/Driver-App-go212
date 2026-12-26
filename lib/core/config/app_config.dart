import 'package:flutter/foundation.dart';

/// Central API configuration for GO212 Driver App
/// - On web: always use production API
/// - On real device (debug OR release): always use production API
/// - localhost only works on emulators, not physical devices
class AppConfig {
  AppConfig._();

  /// Base URL for all API calls.
  /// Defaults to production; override via `--dart-define=GO212_API_BASE_URL=...`.
  static const String baseUrl = String.fromEnvironment(
    'GO212_API_BASE_URL',
    defaultValue: 'https://api.api-go212.online',
  );

  /// Socket server URL.
  /// Defaults to production; override via `--dart-define=GO212_SOCKET_URL=...`.
  static const String socketUrl = String.fromEnvironment(
    'GO212_SOCKET_URL',
    defaultValue: 'https://api.api-go212.online',
  );

  /// Returns true if running on web
  static bool get isWeb => kIsWeb;
}
