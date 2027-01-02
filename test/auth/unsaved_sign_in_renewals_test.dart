// Guard, green on main: a phone that cannot save a renewed sign-in sends the
// newest token at every renewal and stays signed in.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reads work, writes do not.
class _ReadOnly implements TokenStore {
  @override
  Future<String?> readAccess() async => 'a1';
  @override
  Future<String?> readRefresh() async => 'r1';
  @override
  Future<void> save({required String access, required String refresh}) async =>
      throw StateError('store full');
  @override
  Future<void> clear() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  for (final phone in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('T1 ${phone.name}: the renewed sign-in cannot be saved: each '
        'renewal sends the newest token', () async {
      debugDefaultTargetPlatformOverride = phone;
      SharedPreferences.setMockInitialValues({});
      final tokens = SecureTokenStore(override: _ReadOnly());
      var issued = 1;
      var good = 'none';
      var ended = 0;
      final sent = <String>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.example.test',
        ),
        tokens: tokens,
        onSessionExpired: () async => ended++,
        client: MockClient((request) async {
          if (!request.url.path.endsWith('/auth/refresh')) {
            return request.headers['authorization'] == 'Bearer $good'
                ? http.Response('{}', 200)
                : http.Response('{"code":"unauthenticated"}', 401);
          }
          final used =
              (jsonDecode(request.body) as Map)['refreshToken'] as String;
          sent.add(used);
          if (used != 'r$issued') {
            return http.Response('{"code":"unauthenticated"}', 401);
          }
          issued++;
          good = 'a$issued';
          return http.Response(
            jsonEncode({'accessToken': good, 'refreshToken': 'r$issued'}),
            200,
          );
        }),
      );
      for (var renewal = 0; renewal < 3; renewal++) {
        good = 'none';
        await api.get('/api/v1/rider/profile');
      }
      expect(sent, ['r1', 'r2', 'r3']);
      expect(ended, 0);
    });
  }
}
