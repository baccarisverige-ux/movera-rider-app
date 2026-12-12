import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// RIDER-KEYCHAIN (investigation, 2026-12-12): what the rider app does TODAY
/// when the iOS Keychain is locked. The session item uses
/// flutter_secure_storage's default iOS accessibility (readable only while
/// the phone is unlocked; lib/core/auth/secure_token_store.dart:55 has no
/// iOptions), so a read or a write while locked fails with
/// errSecInteractionNotAllowed (-25308). A delete does not need the item's
/// contents and is modelled here as allowed.
///
/// The first two pin behaviour that stays. The last two were the faults
/// found on main (they FAIL there): an unreadable Keychain must never sign
/// the rider out, and a rotated pair the Keychain refused must never be
/// replaced by the old one. This file uses only API that main has, so it
/// runs on main as it is.
const env = AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid');

/// The Keychain as iOS answers while [locked]: reads and writes throw
/// -25308; a delete goes through.
class LockableKeychain implements TokenStore {
  LockableKeychain({this.access, this.refresh});

  String? access;
  String? refresh;
  bool locked = false;

  /// As flutter_secure_storage_darwin reports it (handleResponse).
  Never _deny() => throw PlatformException(
    code: 'Unexpected security result code',
    message: 'Code: -25308, Message: User interaction is not allowed.',
    details: -25308,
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
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // An iPhone, the app in the background (the phone can be locked then).
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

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

  test('a 401 that lands after the phone locked: the refresh token cannot '
      'be read, so the session is kept (no wipe, no Sign in); the call '
      'fails as retryable', () async {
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
    await expectLater(
      api.get('/api/v1/rides/ride_1'),
      throwsA(isA<ApiError>().having((e) => e.isRetryable, 'retryable', true)),
    );
    keychain.locked = false;
    expect(refreshCalls, 0, reason: 'no refresh with an unreadable token');
    expect(expired, 0, reason: 'never a sign-out');
    expect(keychain.access, 'a1');
    expect(keychain.refresh, 'r1');
  });

  test('a refresh that rotates the tokens while locked: the new pair is the '
      'session from then on (never the old one) and goes into the Keychain '
      'on the first read after unlock', () async {
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    final store = SecureTokenStore(override: keychain);
    final api = ApiClient(
      env: env,
      tokens: store,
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
    // Still locked: the rotated pair is what the app uses.
    expect(await store.readRefresh(), 'r2');
    expect(await store.readAccess(), 'a2');
    keychain.locked = false;
    // Unlocked: the first read writes it; the old pair is gone.
    expect(await store.readRefresh(), 'r2');
    expect(keychain.refresh, 'r2');
    expect(keychain.access, 'a2');
  });

  test('Android: a read that fails is no session, exactly as before '
      'RIDER-KEYCHAIN: the 401 ends the session (Sign in)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final keychain = LockableKeychain(access: 'a1', refresh: 'r1');
    var expired = 0;
    final api = ApiClient(
      env: env,
      tokens: SecureTokenStore(override: keychain),
      onSessionExpired: () async => expired++,
      client: MockClient((request) async {
        keychain.locked = true;
        return http.Response(jsonEncode({'code': 'UNAUTHORIZED'}), 401);
      }),
    );
    await expectLater(api.get('/api/v1/rides/ride_1'), throwsA(anything));
    expect(expired, 1, reason: 'the session ended, as on main');
  });
}
