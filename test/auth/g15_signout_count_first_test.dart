// G15 (L on G12/G13): the refresh noted the sign-out count only after its
// two token reads. A sign-out that landed while one of those reads was
// still waiting was then already in the count and was missed: the old
// refresh token, read before the wipe, was sent and its answer saved.
// Now the count is noted first, before both reads.
//
// Held refresh read: red before (the call succeeded and a2/r2 were saved
// after the sign-out), green after. Held access read: green before and
// after (a control: after the sign-out the refresh token reads empty, so
// no refresh is sent at all).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';

/// A memory store that holds one read (a slow Keychain): it takes its
/// value, then waits on [gate] before it answers. [holdAccess]: the second
/// access read (the first is the call's own, the second the refresh's);
/// otherwise the first refresh read.
class _SlowRead extends MemoryTokenStore {
  _SlowRead({required this.holdAccess});

  final bool holdAccess;
  final gate = Completer<void>();
  final reading = Completer<void>();
  var _accessReads = 0;
  var _refreshReads = 0;
  bool armed = false;

  Future<String?> _held(Future<String?> read) async {
    final value = await read;
    reading.complete();
    await gate.future;
    return value;
  }

  @override
  Future<String?> readAccess() {
    if (armed && holdAccess && ++_accessReads == 2) {
      return _held(super.readAccess());
    }
    return super.readAccess();
  }

  @override
  Future<String?> readRefresh() {
    if (armed && !holdAccess && ++_refreshReads == 1) {
      return _held(super.readRefresh());
    }
    return super.readRefresh();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final holdAccess in const [false, true]) {
    final which = holdAccess ? 'access' : 'refresh';
    test('a sign-out while the refresh reads the $which token: nothing is '
        'saved, the call fails', () async {
      final tokens = _SlowRead(holdAccess: holdAccess);
      await tokens.save(access: 'a1', refresh: 'r1');
      var refreshes = 0;
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        tokens: tokens,
        client: MockClient((request) async {
          if (request.url.path.endsWith('/auth/refresh')) {
            refreshes++;
            return http.Response(
              jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2'}),
              200,
            );
          }
          if (request.headers['Authorization'] == 'Bearer a1') {
            return http.Response(jsonEncode({'code': 'UNAUTHORIZED'}), 401);
          }
          return http.Response(jsonEncode({'ok': true}), 200);
        }),
      );
      tokens.armed = true;
      final call = api
          .get('/api/v1/rides/ride_1')
          .then((_) => 'ok', onError: (_) => 'failed');
      await tokens.reading.future;
      await tokens.clear(); // the rider signs out
      tokens.gate.complete();
      expect(await call, 'failed');
      expect(await tokens.readAccess(), isNull);
      expect(await tokens.readRefresh(), isNull);
      if (holdAccess) expect(refreshes, 0);
    });
  }
}
