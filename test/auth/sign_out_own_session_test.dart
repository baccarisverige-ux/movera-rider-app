import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/notifications/firebase_push_service.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// What a sign-out clears belongs to the session it ends.
const _phoneA = '+46701234567';
const _phoneB = '+46701740650';
const _home = 'movera_home_address';

String _token(String phone, int session) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'rider-$phone', 'sid': session})))
      .replaceAll('=', '');
  return 'h.$payload.s';
}

class _Server {
  final tokens = MemoryTokenStore();
  final asked = Completer<void>();
  final answer = Completer<http.Response>();
  final signOuts = <String?>[];
  var refreshes = 0;
  var _sessions = 0;

  late final auth = AuthController(
    auth: AuthRepository(
      tokens: tokens,
      api: ApiClient(tokens: tokens, client: MockClient(_reply)),
    ),
  );

  static http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> _reply(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('/auth/sign-out')) {
      signOuts.add(request.headers['Authorization']);
      if (!asked.isCompleted) asked.complete();
      return answer.future;
    }
    if (path.endsWith('/auth/refresh')) {
      refreshes++;
      return json({'code': 'UNAUTHORIZED'}, 401);
    }
    if (path.endsWith('/auth/otp/verify')) {
      final phone = (jsonDecode(request.body) as Map)['phone'];
      return json({
        'accessToken': _token('$phone', ++_sessions),
        'refreshToken': 'refresh-$_sessions',
        'isNewRider': false,
      });
    }
    return http.Response('{}', 404);
  }

  Future<void> signIn(String phone) async {
    await auth.verifyOtp(
      challenge: OtpChallenge(
        phone: phone,
        requestId: 'q',
        sessionId: 's',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        retryAfter: Duration.zero,
      ),
      code: '1234',
    );
    await pumpEventQueue();
  }
}

Future<String?> _savedHome() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs.getString(_home);
}

Future<void> _saveHome(String value) async =>
    (await SharedPreferences.getInstance()).setString(_home, value);

/// A phone that takes long to remove the saved address.
class _SlowRemove extends InMemorySharedPreferencesStore {
  _SlowRemove(super.data) : super.withData();
  final removing = Completer<void>();
  final go = Completer<void>();

  @override
  Future<bool> remove(String key) async {
    if (key == 'flutter.$_home') {
      if (!removing.isCompleted) removing.complete();
      await go.future;
    }
    return super.remove(key);
  }
}

class _Gateway implements FirebasePushGateway {
  @override
  Future<void> initialize(AppEnv environment) async {}
  @override
  Future<PushAuthorizationStatus> requestPermission() async =>
      PushAuthorizationStatus.authorized;
  @override
  Future<void> ensureAppleTransportReady() async {}
  @override
  Future<String?> getToken({String? vapidKey}) async => 'phone-address';
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<PushPayload> get onForegroundMessage => const Stream.empty();
  @override
  Stream<PushPayload> get onOpenedMessage => const Stream.empty();
  @override
  Future<PushPayload?> getInitialMessage() async => null;
  @override
  Future<void> deleteToken() async {}
}

class _SlowSignOut extends AuthController {
  _SlowSignOut() : super(auth: AuthRepository(tokens: MemoryTokenStore()));
  final finish = Completer<void>();
  @override
  Future<void> signOut() => finish.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
  });

  test('the same rider signs in again during a slow sign-out: signed in, the '
      'saved address kept', () async {
    final server = _Server();
    await server.signIn(_phoneA);
    await _saveHome('Home of A');
    final leaving = server.auth.signOut();
    await server.asked.future;
    await server.signIn(_phoneA);
    server.answer.complete(_Server.json({}));
    await leaving;
    expect(await server.tokens.readAccess(), _token(_phoneA, 2));
    expect(await _savedHome(), 'Home of A');
  });

  test('the old session is refused after the new sign-in: the sign-out is '
      'not sent again with the new session, which stays', () async {
    final server = _Server();
    await server.signIn(_phoneA);
    final leaving = server.auth.signOut();
    await server.asked.future;
    await server.signIn(_phoneB);
    await _saveHome('Home of B');
    server.answer.complete(_Server.json({'code': 'UNAUTHORIZED'}, 401));
    await leaving.then((_) {}, onError: (Object _) {});
    expect(server.signOuts, ['Bearer ${_token(_phoneA, 1)}']);
    expect(server.refreshes, 0);
    expect(await server.tokens.readAccess(), _token(_phoneB, 2));
    expect(await _savedHome(), 'Home of B');
  });

  test('a sign-out without a network clears everything, as before', () async {
    final server = _Server();
    await server.signIn(_phoneA);
    await _saveHome('Home of A');
    final leaving = server.auth.signOut();
    await server.asked.future;
    server.answer.completeError(http.ClientException('no network'));
    await expectLater(leaving, throwsA(anything));
    expect(await server.tokens.readAccess(), isNull);
    expect(await server.tokens.readRefresh(), isNull);
    expect(await _savedHome(), isNull);
  });

  test('the sign-out of a deleted account clears everything', () async {
    final server = _Server();
    await server.signIn(_phoneA);
    await _saveHome('Home of A');
    await server.auth.signOutLocally();
    expect(server.signOuts, isEmpty);
    expect(await server.tokens.readAccess(), isNull);
    expect(await _savedHome(), isNull);
  });

  test('a sign-in waits for a wipe under way: it takes nothing that is '
      'saved after it', () async {
    final store = _SlowRemove({'flutter.$_home': 'Home of A'});
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = original);
    await (await SharedPreferences.getInstance()).reload();
    await UserDataWipe.enterSessionAs('sub:a');
    final wipe = UserDataWipe.run();
    await store.removing.future;
    final entering = UserDataWipe.enterSessionAs('sub:a').then((_) async {
      await _saveHome('New home of A');
    });
    await pumpEventQueue();
    store.go.complete();
    await wipe;
    await entering;
    expect(await _savedHome(), 'New home of A');
  });

  test('push registered while the old sign-out still removes this phone: the '
      'phone stays registered', () async {
    const env = AppEnv(
      flavor: AppFlavor.production,
      apiBaseUrl: 'https://api.movera.example',
      firebaseApiKey: 'api-key',
      firebaseAppId: 'app-id',
      firebaseMessagingSenderId: 'sender-id',
      firebaseProjectId: 'project-id',
    );
    final removing = Completer<void>();
    final go = Completer<void>();
    final registered = <String>{};
    final push = FirebasePushService(
      environment: env,
      gateway: _Gateway(),
      api: ApiClient(
        env: env,
        client: MockClient((request) async {
          final off = request.url.path.endsWith('/unregister');
          if (off) {
            removing.complete();
            await go.future;
            registered.clear();
          } else {
            registered.add('phone-address');
          }
          return _Server.json({'status': off ? 'unregistered' : 'registered'});
        }),
      ),
    );
    addTearDown(push.dispose);
    await push.register();
    expect(registered, isNotEmpty);
    final leaving = push.unregister();
    await removing.future;
    final next = push.register();
    await pumpEventQueue();
    go.complete();
    await leaving;
    await next;
    expect(registered, isNotEmpty);
  });

  for (final newer in [true, false]) {
    testWidgets(
      'the end of a sign-out ${newer ? 'after a newer sign-in '
                'leaves the page alone' : 'opens Sign in'}',
      (tester) async {
        final key = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(navigatorKey: key, home: const Text('the map')),
        );
        final auth = _SlowSignOut();
        final done = signOutAndShowSignIn(
          auth: auth,
          navigator: key.currentState,
        );
        if (newer) AuthRepository.signInCount++;
        auth.finish.complete();
        await done;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(SignIn), newer ? findsNothing : findsOneWidget);
        expect(find.text('the map'), newer ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
