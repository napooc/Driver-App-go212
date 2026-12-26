import 'dart:convert';
import 'package:driver_app/core/network/driver_api_client.dart';
import 'package:driver_app/core/services/app_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MemTokenStorage extends TokenStorage {
  final Map<String, String> _store = {};

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async => _store[key] = value;
}

void main() {
  test('attaches Bearer token and retries once after 401 refresh', () async {
    final storage = _MemTokenStorage();
    await storage.saveTokens(accessToken: 'expired', refreshToken: 'ref-1');

    var refreshCalls = 0;
    final seenAuthHeaders = <String?>[];
    final mock = MockClient((req) async {
      if (req.url.path == '/api/v1/auth/refresh') {
        refreshCalls++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['refresh_token'], 'ref-1');
        return http.Response(
          jsonEncode({
            'data': {
              'access_token': 'fresh-tok',
              'refresh_token': 'ref-2',
            },
          }),
          200,
        );
      }
      seenAuthHeaders.add(req.headers['Authorization']);
      if (req.headers['Authorization'] == 'Bearer expired') {
        return http.Response('{"error":"expired"}', 401);
      }
      return http.Response('{"ok":true}', 200);
    });

    final client = DriverApiClient(
      httpClient: mock,
      tokenStorage: storage,
      baseUrl: 'https://test.go212.local',
    );

    final res = await client.get('/api/v1/test');
    expect(res.statusCode, 200);
    expect(refreshCalls, 1);
    expect(seenAuthHeaders, ['Bearer expired', 'Bearer fresh-tok']);
    expect(await storage.getAccessToken(), 'fresh-tok');
    expect(await storage.getRefreshToken(), 'ref-2');
  });

  test('concurrent 401 responses share a single-flight refresh call', () async {
    final storage = _MemTokenStorage();
    await storage.saveTokens(accessToken: 'expired', refreshToken: 'ref-1');

    var refreshCalls = 0;
    final mock = MockClient((req) async {
      if (req.url.path == '/api/v1/auth/refresh') {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 25));
        return http.Response(
          jsonEncode({
            'data': {'access_token': 'rotated'},
          }),
          200,
        );
      }
      if (req.headers['Authorization'] == 'Bearer expired') {
        return http.Response('{}', 401);
      }
      return http.Response('{"ok":true}', 200);
    });

    final client = DriverApiClient(
      httpClient: mock,
      tokenStorage: storage,
      baseUrl: 'https://test.go212.local',
    );

    final responses = await Future.wait([
      client.get('/api/v1/a'),
      client.get('/api/v1/b'),
      client.get('/api/v1/c'),
    ]);

    expect(responses.every((r) => r.statusCode == 200), isTrue);
    expect(refreshCalls, 1);
    expect(await storage.getAccessToken(), 'rotated');
  });

  test('refresh returning 401 clears tokens and notifies onSessionExpired',
      () async {
    final storage = _MemTokenStorage();
    await storage.saveTokens(accessToken: 'expired', refreshToken: 'revoked');
    var expiredFired = 0;

    final mock = MockClient((req) async {
      if (req.url.path == '/api/v1/auth/refresh') {
        return http.Response('{"message":"revoked"}', 401);
      }
      return http.Response('{}', 401);
    });

    final client = DriverApiClient(
      httpClient: mock,
      tokenStorage: storage,
      baseUrl: 'https://test.go212.local',
      onSessionExpired: () => expiredFired++,
    );

    final res = await client.get('/api/v1/protected');
    expect(res.statusCode, 401);
    expect(expiredFired, 1);
    expect(await storage.getAccessToken(), isNull);
    expect(await storage.getRefreshToken(), isNull);
  });

  test('refresh network failure preserves existing session tokens', () async {
    final storage = _MemTokenStorage();
    await storage.saveTokens(accessToken: 'expired', refreshToken: 'ref-1');
    var expiredFired = 0;

    final mock = MockClient((req) async {
      if (req.url.path == '/api/v1/auth/refresh') {
        throw Exception('SocketException: offline');
      }
      return http.Response('{}', 401);
    });

    final client = DriverApiClient(
      httpClient: mock,
      tokenStorage: storage,
      baseUrl: 'https://test.go212.local',
      onSessionExpired: () => expiredFired++,
    );

    final res = await client.get('/api/v1/protected');
    expect(res.statusCode, 401);
    expect(expiredFired, 0);
    expect(await storage.getAccessToken(), 'expired');
    expect(await storage.getRefreshToken(), 'ref-1');
  });
}
