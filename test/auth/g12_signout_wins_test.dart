// G12 (K on G10, 2026-12-22): a token refresh that began before a sign-out
// must not save its new pair after it. Before: the refresh answered 200
// after clear(), save() wrote the pair and cleared the signed-out mark, so
// the next start was signed in again. Now a refresh answer that began
// before a sign-out is dropped and the waiting call fails as signed out.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';

const _env = AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid');

/// An API whose refresh answers are held until the test lets them go.
class _Server {
  final gates = <Completer<void>>[];
  final refreshStarted = StreamController<int>.broadcast();
  var refreshes = 0;

  http.Client get client => MockClient((request) async {
    if (request.url.path.endsWith('/auth/refresh')) {
      final n = ++refreshes;
      final gate = Completer<void>();
      gates.add(gate);
      refreshStarted.add(n);
      await gate.future;
      return http.Response(
        jsonEncode({'accessToken': 'a${n + 1}', 'refreshToken': 'r${n + 1}'}),
        200,
      );
    }
    final auth = request.headers['Authorization'] ?? '';
    // Only the first pair is refused: a new access token is accepted.
    if (auth == 'Bearer a1') {
      return http.Response(jsonEncode({'code': 'UNAUTHORIZED'}), 401);
    }
    return http.Response(jsonEncode({'ok': true}), 200);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final secure in const [false, true]) {
    final name = secure ? 'SecureTokenStore' : 'MemoryTokenStore';

    Future<(TokenStore, MemorySignedOutMark)> store() async {
      final mark = MemorySignedOutMark();
      final TokenStore tokens = secure
          ? SecureTokenStore(override: MemoryTokenStore(), signedOut: mark)
          : MemoryTokenStore();
      await tokens.save(access: 'a1', refresh: 'r1');
      return (tokens, mark);
    }

    test('$name: a refresh answer that lands after a sign-out is dropped; '
        'the rider stays signed out', () async {
      final server = _Server();
      final (tokens, mark) = await store();
      var expired = 0;
      final api = ApiClient(
        env: _env,
        tokens: tokens,
        client: server.client,
        onSessionExpired: () async => expired++,
      );
      final started = server.refreshStarted.stream.first;
      final call = api.get('/api/v1/rides/ride_1');
      final outcome = call.then((_) => 'ok', onError: (_) => 'failed');
      await started;
      // The rider signs out while the refresh is on its way.
      await tokens.clear();
      server.gates.single.complete();
      expect(await outcome, 'failed');
      expect(await tokens.readAccess(), isNull);
      expect(await tokens.readRefresh(), isNull);
      if (secure) expect(mark.value, isTrue, reason: 'signed-out mark');
      // The rider signed out themselves: no "session expired" on top.
      expect(expired, 0);
    });

    test('$name: control, no sign-out: the new pair is saved', () async {
      final server = _Server();
      final (tokens, mark) = await store();
      final api = ApiClient(env: _env, tokens: tokens, client: server.client);
      final started = server.refreshStarted.stream.first;
      final call = api.get('/api/v1/rides/ride_1');
      await started;
      server.gates.single.complete();
      expect(await call, {'ok': true});
      expect(await tokens.readAccess(), 'a2');
      expect(await tokens.readRefresh(), 'r2');
      if (secure) expect(mark.value, isFalse);
    });

    test('$name: two refreshes, a sign-out between them: only the one '
        'started after the sign-out saves', () async {
      final server = _Server();
      final (tokens, _) = await store();
      final api = ApiClient(env: _env, tokens: tokens, client: server.client);
      // Refresh 1 starts, then the rider signs out and signs in again.
      final first = server.refreshStarted.stream.first;
      final call1 = api
          .get('/api/v1/rides/ride_1')
          .then((_) => 'ok', onError: (_) => 'failed');
      await first;
      await tokens.clear();
      await tokens.save(access: 'a1', refresh: 'r1b');
      server.gates[0].complete();
      expect(await call1, 'failed');
      // The dropped answer neither saves nor ends the new session.
      expect(await tokens.readAccess(), 'a1');
      expect(await tokens.readRefresh(), 'r1b');
      // A refresh that starts after the sign-out saves its pair.
      final second = server.refreshStarted.stream.first;
      final call2 = api.get('/api/v1/rides/ride_2');
      await second;
      server.gates[1].complete();
      expect(await call2, {'ok': true});
      expect(await tokens.readRefresh(), 'r3');
    });
  }
}
