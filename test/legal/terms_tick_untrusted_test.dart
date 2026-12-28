// The terms tick in a run that cannot tell whose data is on the phone
// (`RunTrust`): nothing kept there is sent as the signed-in rider's, and
// the yes given at a new sign-in is not lost with that run's memory.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/core/legal/terms_tick.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _token(String rider) =>
    'h.${base64Url.encode(utf8.encode('{"sub":"$rider"}'))}.s';

TermsTick _tick(int version) => TermsTick(
  country: 'SE',
  version: version,
  at: DateTime.utc(2026, 12, 25, 10),
);

final _challenge = OtpChallenge(
  phone: '+46700000000',
  requestId: 'r1',
  sessionId: 's1',
  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  retryAfter: Duration.zero,
);

class _World {
  final tokens = MemoryTokenStore();
  final versions = <Object?>[];
  String rider = 'rider-a';

  late final api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.test.movera.invalid',
    ),
    client: MockClient(_answer),
    tokens: tokens,
  );
  late final legal = RiderLegalController(
    api: api,
    country: () async => 'SE',
    account: () => UserDataWipe.sessionRider(tokens),
  );

  Future<http.Response> _answer(http.Request request) async {
    http.Response json(int status, Object? body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );
    final path = request.url.path;
    if (path.endsWith('/auth/otp/verify')) {
      return json(200, {
        'accessToken': _token(rider),
        'refreshToken': 'refresh',
        'isNewRider': false,
      });
    }
    if (path.endsWith('/account/legal/accept')) {
      versions.add((jsonDecode(request.body) as Map)['version']);
      return http.Response('', 204);
    }
    return json(404, {'code': 'not_found', 'message': 'x'});
  }

  /// The code is right; then what the app does after a sign-in.
  Future<void> signIn() async {
    await AuthController(
      auth: AuthRepository(api: api, tokens: tokens),
    ).verifyOtp(challenge: _challenge, code: '1234');
    await start();
  }

  Future<void> start() async {
    legal.signedIn();
    await legal.sendTick(first: true);
  }
}

Future<String?> _saved(String key) async =>
    (await SharedPreferences.getInstance()).getString(key);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _World world;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserDataWipe.debugResetSessionTrust();
    world = _World();
  });
  tearDown(() {
    world.legal.dispose();
    UserDataWipe.debugResetSessionTrust();
  });

  test('data not trusted: a tick left on the phone is not sent for the '
      'signed-in rider, and stays as it is', () async {
    await TermsTickStore.ticked(_tick(2));
    final left = await _saved(TermsTickStore.tickedKey);
    UserDataWipe.debugDistrustPhoneData();
    await world.tokens.save(access: _token('rider-a'), refresh: 'r');
    await world.start();
    expect(world.versions, isEmpty);
    expect(await _saved(TermsTickStore.tickedKey), left);
    expect(await _saved(TermsTickStore.keptKey), isNull);
  });

  test('data not trusted: a kept record is not sent in that run; the next '
      'trusted one sends it for its own account', () async {
    await world.tokens.save(access: _token('rider-a'), refresh: 'r');
    final account = await UserDataWipe.sessionRider(world.tokens);
    await TermsTickStore.ticked(_tick(3));
    await TermsTickStore.claim(account!, () => 'key-1');
    UserDataWipe.debugDistrustPhoneData();
    await world.start();
    expect(world.versions, isEmpty);
    UserDataWipe.debugResetSessionTrust();
    await world.start();
    expect(world.versions, [3]);
  });

  test('data not trusted, then a sign-in without a tick: one left on the '
      'phone is not that rider\'s yes', () async {
    await TermsTickStore.ticked(_tick(2));
    UserDataWipe.debugDistrustPhoneData();
    await TermsTickStore.ticked(null);
    await world.signIn();
    expect(UserDataWipe.phoneDataTrusted, isTrue);
    expect(world.versions, isEmpty);
  });

  test('data not trusted, then a sign-in with a tick: that yes is sent, not '
      'the one left on the phone', () async {
    await TermsTickStore.ticked(_tick(2));
    UserDataWipe.debugDistrustPhoneData();
    await TermsTickStore.ticked(_tick(3));
    await world.signIn();
    expect(world.versions, [3]);
  });

  test('data not trusted and a token without a rider: nobody is named from '
      'the phone', () async {
    await UserDataWipe.enterSessionAs('sub:rider-a');
    await world.tokens.save(access: 'opaque', refresh: 'r');
    expect(await UserDataWipe.sessionRider(world.tokens), isNotNull);
    UserDataWipe.debugDistrustPhoneData();
    expect(await UserDataWipe.sessionRider(world.tokens), isNull);
  });
}
