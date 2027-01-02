import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A newer sign-in comes before the old sign-out has told the server: the old
/// session still ends there, with its own token, and the new one lives.
const _phoneA = '+46701234567';
const _phoneB = '+46701740650';
const _home = 'movera_home_address';

/// Keeps the sessions as the server does: a sign-out ends the one it carries.
class _Server {
  final tokens = MemoryTokenStore();
  final live = <String>{};
  final signOuts = <String>[];
  bool signOutFails = false;
  var _sessions = 0;

  late final api = ApiClient(tokens: tokens, client: MockClient(_reply));

  static http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Future<http.Response> _reply(http.Request request) async {
    final path = request.url.path;
    if (path.endsWith('/auth/sign-out')) {
      final bearer = request.headers['Authorization']!.substring(7);
      signOuts.add(bearer);
      if (signOutFails) throw http.ClientException('no network');
      live.remove(bearer);
      return json({});
    }
    if (path.endsWith('/auth/otp/verify')) {
      final phone = (jsonDecode(request.body) as Map)['phone'];
      final payload = base64Url
          .encode(
            utf8.encode(jsonEncode({'sub': 'rider-$phone', 'n': ++_sessions})),
          )
          .replaceAll('=', '');
      live.add('h.$payload.s');
      return json({
        'accessToken': 'h.$payload.s',
        'refreshToken': 'refresh-$_sessions',
        'isNewRider': false,
      });
    }
    return http.Response('{}', 404);
  }
}

/// The phone's push address: whose it is, and a removal that can be slow.
class _Push extends NoopPushService {
  _Push(this.tokens);
  final TokenStore tokens;
  final removing = Completer<void>();
  Completer<void>? slow;
  String? registeredFor;
  var removals = 0;

  @override
  Future<void> register() async => registeredFor = await tokens.readAccess();

  @override
  Future<void> unregister() async {
    removals++;
    if (!removing.isCompleted) removing.complete();
    await slow?.future;
  }
}

class _SlowSosStore extends PendingSosStore {
  _SlowSosStore(this.go);
  final Completer<void> go;

  @override
  Future<void> save(PendingSos sos) => go.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Server server;
  late _Push push;
  late AuthController auth;
  late Completer<void> go;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    await SosSender.resetForTesting();
    server = _Server();
    push = _Push(server.tokens);
    go = Completer<void>();
    auth = AuthController(
      auth: AuthRepository(tokens: server.tokens, api: server.api),
      pushPermission: PushPermissionGate(push: push, enabled: false),
      push: push,
    );
  });
  tearDown(() async {
    await SosSender.resetForTesting();
    await FindingDriverController.debugStopReconnectFlush();
  });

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

  /// Something the sign-out waits for before it tells the server.
  Future<void> makeSlow(String step) async {
    ApiClient held() => ApiClient(
      tokens: MemoryTokenStore(),
      client: MockClient((_) async {
        await go.future;
        return _Server.json({'code': 'not_found'}, 404);
      }),
    );
    switch (step) {
      case 'a queued cancel':
        await PendingCancelStore.enqueue(rideId: 'ride_1', expectedVersion: 1);
        unawaited(FindingDriverController.flushPendingCancels(api: held()));
      case 'a kept SOS':
        final sender = SosSender(
          held(),
          pending: _SlowSosStore(go),
          retryInBackground: false,
          sleep: (_) async {},
        );
        unawaited(
          sender.send('trip_1').then<void>((_) {}, onError: (Object _) {}),
        );
      case 'the push removal':
        push.slow = go;
    }
  }

  for (final step in ['a queued cancel', 'a kept SOS', 'the push removal']) {
    for (final (who, phone) in [
      ('another rider', _phoneB),
      ('the same rider', _phoneA),
    ]) {
      test('$who signs in while the sign-out waits for $step: the old session '
          'ends on the server, the new one and its things stay', () async {
        await signIn(_phoneA);
        final old = (await server.tokens.readAccess())!;
        await makeSlow(step);
        final leaving = auth.signOut();
        await pumpEventQueue();
        expect(server.signOuts, isEmpty, reason: 'still waiting');

        await signIn(phone);
        final current = (await server.tokens.readAccess())!;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_home, 'New home');
        var told = 0;
        if (step == 'a queued cancel') {
          // The new rider's own kept SOS is not given up on.
          await const PendingSosStore().save(
            const PendingSos(key: 'k', tripId: 'trip_2', body: {}),
          );
          SosSender.onGivenUp = () => told++;
        }
        go.complete();
        await leaving;
        await pumpEventQueue();

        expect(server.signOuts, [old]);
        expect(server.live, {current});
        expect(await server.tokens.readAccess(), current);
        expect(await server.tokens.readRefresh(), 'refresh-2');
        expect(push.registeredFor, current);
        expect(push.removals, step == 'the push removal' ? 1 : 0);
        expect(told, 0);
        await prefs.reload();
        expect(prefs.getString(_home), 'New home');
      });
    }
  }

  test('the old session cannot be ended now (no network): no error, the new '
      'one stays', () async {
    await signIn(_phoneA);
    final old = (await server.tokens.readAccess())!;
    await makeSlow('the push removal');
    final leaving = auth.signOut();
    await push.removing.future;
    await signIn(_phoneB);
    final current = await server.tokens.readAccess();
    server.signOutFails = true;
    go.complete();
    await leaving;
    expect(server.signOuts, everyElement(old));
    expect(server.signOuts, isNotEmpty);
    expect(await server.tokens.readAccess(), current);
  });
}
