import 'dart:async';
import 'dart:convert';
import 'package:driver_app/core/config/app_config.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Centralized HTTP client for the GO212 Driver App.
///
/// Features:
/// - Injects `Authorization: Bearer <access_token>` on authenticated requests.
/// - Single-flight `401` refresh lock: concurrent failing requests share a
///   single `POST /api/v1/auth/refresh` call and retry once on success.
/// - Clears tokens and calls [onSessionExpired] ONLY when refresh is
///   explicitly rejected (`401`/`403`); preserves session on offline/5xx.
class DriverApiClient {
  DriverApiClient({
    http.Client? httpClient,
    TokenStorage? tokenStorage,
    String? baseUrl,
    this.onSessionExpired,
    this.onTokenRefreshed,
  })  : _http = httpClient ?? http.Client(),
        _storage = tokenStorage ?? AppStorage.tokens,
        _baseUrl = baseUrl ?? AppConfig.baseUrl;

  static final DriverApiClient instance = DriverApiClient();

  final http.Client _http;
  final TokenStorage _storage;
  final String _baseUrl;

  /// Invoked when the refresh token is explicitly rejected (`401`/`403`).
  VoidCallback? onSessionExpired;

  /// Invoked after a successful token refresh so availability revalidates.
  VoidCallback? onTokenRefreshed;

  Future<bool>? _inFlightRefresh;
  int _authGeneration = 0;

  /// Invalidates any in-flight refresh so stale responses from a previous
  /// driver session cannot overwrite storage or fire [onSessionExpired].
  void invalidateSession() {
    _authGeneration++;
  }

  Uri _uri(String path) =>
      path.startsWith('http://') || path.startsWith('https://')
          ? Uri.parse(path)
          : Uri.parse('$_baseUrl$path');

  Future<http.Response> get(
    String path, {
    Duration timeout = const Duration(seconds: 10),
    bool authenticated = true,
  }) =>
      _send(
        method: 'GET',
        path: path,
        timeout: timeout,
        authenticated: authenticated,
      );

  Future<http.Response> post(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 10),
    bool authenticated = true,
  }) =>
      _send(
        method: 'POST',
        path: path,
        body: body,
        timeout: timeout,
        authenticated: authenticated,
      );

  Future<http.Response> patch(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 10),
    bool authenticated = true,
  }) =>
      _send(
        method: 'PATCH',
        path: path,
        body: body,
        timeout: timeout,
        authenticated: authenticated,
      );

  Future<http.Response> delete(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 10),
    bool authenticated = true,
  }) =>
      _send(
        method: 'DELETE',
        path: path,
        body: body,
        timeout: timeout,
        authenticated: authenticated,
      );

  Future<http.Response> _send({
    required String method,
    required String path,
    Object? body,
    required Duration timeout,
    required bool authenticated,
    bool isRetry = false,
  }) async {
    final headers = <String, String>{};
    String? encodedBody;
    if (body != null) {
      headers['Content-Type'] = 'application/json';
      encodedBody = body is String ? body : jsonEncode(body);
    }

    if (authenticated) {
      final token = await _storage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    final uri = _uri(path);
    final http.Response res;
    switch (method) {
      case 'GET':
        res = await _http.get(uri, headers: headers).timeout(timeout);
        break;
      case 'POST':
        res = await _http
            .post(uri, headers: headers, body: encodedBody)
            .timeout(timeout);
        break;
      case 'PATCH':
        res = await _http
            .patch(uri, headers: headers, body: encodedBody)
            .timeout(timeout);
        break;
      case 'DELETE':
        res = await _http
            .delete(uri, headers: headers, body: encodedBody)
            .timeout(timeout);
        break;
      default:
        throw UnsupportedError('Unsupported HTTP method: $method');
    }

    if (authenticated && !isRetry && res.statusCode == 401) {
      final refreshed = await refreshSession();
      if (refreshed) {
        return _send(
          method: method,
          path: path,
          body: body,
          timeout: timeout,
          authenticated: true,
          isRetry: true,
        );
      }
    }

    return res;
  }

  /// Refreshes the JWT access token using a single-flight lock so concurrent
  /// `401` responses share exactly one `/api/v1/auth/refresh` request.
  ///
  /// Returns `true` if fresh tokens were persisted.
  Future<bool> refreshSession() {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final future = _performRefresh();
    _inFlightRefresh = future;
    future.whenComplete(() {
      if (identical(_inFlightRefresh, future)) {
        _inFlightRefresh = null;
      }
    });
    return future;
  }

  Future<bool> _performRefresh() async {
    final gen = _authGeneration;
    final refreshToken = await _storage.getRefreshToken();
    if (gen != _authGeneration) return false;
    if (refreshToken == null || refreshToken.isEmpty) {
      await _storage.clearTokens();
      if (gen == _authGeneration) onSessionExpired?.call();
      return false;
    }

    try {
      final res = await _http
          .post(
            _uri('/api/v1/auth/refresh'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 6));

      if (gen != _authGeneration) return false;

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map ? decoded['data'] : null;
        final newAccess = data is Map ? data['access_token']?.toString() : null;
        final newRefresh =
            data is Map ? data['refresh_token']?.toString() : null;
        if (newAccess != null && newAccess.isNotEmpty) {
          if (gen != _authGeneration) return false;
          await _storage.saveTokens(
            accessToken: newAccess,
            refreshToken: (newRefresh != null && newRefresh.isNotEmpty)
                ? newRefresh
                : null,
          );
          if (gen == _authGeneration) {
            onTokenRefreshed?.call();
          }
          return true;
        }
        return false;
      }

      if (res.statusCode == 401 || res.statusCode == 403) {
        if (gen != _authGeneration) return false;
        await _storage.clearTokens();
        if (gen == _authGeneration) onSessionExpired?.call();
        return false;
      }

      // 5xx / 429 — preserve session so transient errors never log driver out.
      return false;
    } catch (_) {
      // Offline / timeout — preserve session.
      return false;
    }
  }
}
