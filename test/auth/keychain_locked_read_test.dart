import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';

/// RIDER-KEYCHAIN (investigation, 2026-12-12): what the rider app does TODAY
/// when the iOS Keychain is locked. The session item uses
/// flutter_secure_storage's default iOS accessibility (readable only while
/// the phone is unlocked; lib/core/auth/secure_token_store.dart:55 has no
/// iOptions), so a read or a write while locked fails with
/// errSecInteractionNotAllowed (-25308). A delete does not need the item's
/// contents and is modelled here as allowed.
///
/// These tests pin today's behaviour (they pass on main). Each one that
/// ends with "FAULT" shows a real problem the fix must remove; the fix
/// flips those expectations.
const env = AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid');

/// The Keychain as iOS answers while [locked]: reads and writes throw
/// -25308; a delete goes through.
class LockableKeychain implements TokenStore {
  LockableKeychain({this.access, this.refresh});

  String? access;
  String? refresh;
  bool locked = false;

  Never _deny() => throw PlatformException(
    code: '-25308',
    message: 'errSecInteractionNotAllowed',
  );

  @override
  Future<String?> readAccess() async => locked ? _deny() : access;

  @override
  Future<String?> readRefresh() async => locked ? _deny() : refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    if (locked) _deny();
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a locked read is caught and reads as "no session" (null): no '
      'crash, the tokens stay in the Keychain', () async {
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    final store = SecureTokenStore(override: keychain);
    keychain.locked = true;
    expect(await store.readAccess(), isNull);
    expect(await store.readRefresh(), isNull);
    keychain.locked = false;
    expect(await store.readAccess(), 'a1');
  });

  test('a call while locked is held back as no_session 401; the session '
      'is not expired', () async {
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    var expired = 0;
    var sent = 0;
    final api = ApiClient(
      env: env,
      tokens: SecureTokenStore(override: keychain),
      onSessionExpired: () async => expired++,
      client: MockClient((request) async {
        sent++;
        return http.Response('{}', 200);
      }),
    );
    keychain.locked = true;
    await expectLater(
      api.get('/api/v1/rides/ride_1'),
      throwsA(
        isA<ApiError>()
            .having((e) => e.code, 'code', ApiClient.noSessionCode)
            .having((e) => e.statusCode, 'status', 401),
      ),
    );
    expect(sent, 0, reason: 'not sent without a token');
    expect(expired, 0);
    keychain.locked = false;
    expect(keychain.refresh, 'r1');
  });

  test('a 401 that lands after the phone locked: the refresh token reads '
      'as missing, the session is expired and the Keychain WIPED -> a '
      'false sign-out (FAULT)', () async {
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    var expired = 0;
    var refreshCalls = 0;
    final api = ApiClient(
      env: env,
      tokens: SecureTokenStore(override: keychain),
      onSessionExpired: () async => expired++,
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/refresh')) {
          refreshCalls++;
          return http.Response('{}', 500);
        }
        // The request left unlocked; the phone locks before the answer.
        keychain.locked = true;
        return http.Response(jsonEncode({'code': 'UNAUTHORIZED'}), 401);
      }),
    );
    await expectLater(api.get('/api/v1/rides/ride_1'), throwsA(anything));
    keychain.locked = false;
    // TODAY: the refresh endpoint was never asked; the readable-later
    // session was deleted and the rider is sent to Sign in.
    expect(refreshCalls, 0);
    expect(expired, 1);
    expect(keychain.access, isNull);
    expect(keychain.refresh, isNull);
  });

  test('a refresh that rotates the tokens while locked: the new pair is '
      'kept in memory only; after unlock the Keychain still holds the '
      'refresh token the server has rotated away (FAULT)', () async {
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    final api = ApiClient(
      env: env,
      tokens: SecureTokenStore(override: keychain),
      onSessionExpired: () async {},
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/refresh')) {
          // The phone locks while the refresh is on its way.
          keychain.locked = true;
          return http.Response(
            jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2'}),
            200,
          );
        }
        final bearer = request.headers['authorization'];
        if (bearer == 'Bearer a2') return http.Response('{"ok":true}', 200);
        return http.Response(jsonEncode({'code': 'UNAUTHORIZED'}), 401);
      }),
    );
    await api.get('/api/v1/rides/ride_1');
    keychain.locked = false;
    // TODAY: r1 (rotated away by the server) is what the app reads from now
    // on; once the server's reuse window ends, the next refresh is refused
    // and the rider is signed out with a "session refused" notice.
    expect(keychain.refresh, 'r1');
    expect(keychain.access, 'a1');
  });
}
