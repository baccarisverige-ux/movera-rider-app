import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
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
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The terms box ticked at sign-in is stored at the server: the version the
/// page could open then, once, and again until the server has it.

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.test.movera.invalid',
);

String _token(String rider) =>
    'h.${base64Url.encode(utf8.encode('{"sub":"$rider"}'))}.s';

class _World {
  final tokens = MemoryTokenStore();
  final accepts = <Map<String, Object?>>[];
  final acceptKeys = <String?>[];
  final acceptTokens = <String?>[];
  int version = 3;
  int? reacceptFrom;
  bool legalDown = false;

  /// 204, 503, 400 or 409 (`terms_version_not_current`).
  int acceptStatus = 204;
  String rider = 'rider-a';

  late final api = ApiClient(
    env: _env,
    client: MockClient(_answer),
    tokens: tokens,
  );
  late final auth = AuthController(
    auth: AuthRepository(api: api, tokens: tokens),
  );
  late RiderLegalController legal = newLegal();

  RiderLegalController newLegal() => RiderLegalController(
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
    if (path.startsWith('/api/v1/legal/')) {
      if (legalDown) return json(404, {'code': 'not_found', 'message': 'x'});
      const doc = {
        'title': {'en': 'Terms'},
        'text': {'en': 'Text'},
      };
      return json(200, {
        'country': 'SE',
        'version': version,
        'reaccept': false,
        'reacceptFrom': reacceptFrom,
        'terms': doc,
        'privacy': doc,
      });
    }
    if (path.endsWith('/auth/otp/request')) {
      return json(200, {
        'requestId': 'r1',
        'sessionId': 's1',
        'expiresAt': DateTime.now()
            .add(const Duration(minutes: 5))
            .toUtc()
            .toIso8601String(),
        'retryAfterSeconds': 30,
      });
    }
    if (path.endsWith('/auth/otp/verify')) {
      return json(200, {
        'accessToken': _token(rider),
        'refreshToken': 'refresh',
        'isNewRider': false,
      });
    }
    if (path.endsWith('/account/legal/accept')) {
      accepts.add((jsonDecode(request.body) as Map).cast());
      acceptKeys.add(request.headers['Idempotency-Key']);
      acceptTokens.add(request.headers['Authorization']);
      return switch (acceptStatus) {
        204 => http.Response('', 204),
        409 => json(409, {
          'code': 'conflict',
          'message': 'x',
          'reason': 'terms_version_not_current',
        }),
        400 => json(400, {
          'code': 'invalid_request',
          'message': 'x',
          'reason': 'invalid_body',
        }),
        _ => json(503, {'code': 'unavailable', 'message': 'x'}),
      };
    }
    return json(404, {'code': 'not_found', 'message': 'x'});
  }

  /// The phone code is right; then what the app does after a sign-in.
  Future<void> enterCode() async {
    await auth.verifyOtp(
      challenge: auth.lastChallenge ?? _challenge,
      code: '1234',
    );
    await afterSignIn();
  }

  Future<void> afterSignIn() async {
    legal.signedIn();
    await legal.sendTick(first: true);
    await legal.load();
  }

  /// A new app start with the stored session.
  Future<void> restart() async {
    legal.dispose();
    legal = newLegal();
    await afterSignIn();
  }

  Future<void> signOut() async {
    legal.signedOut();
    await tokens.clear();
    await UserDataWipe.run();
  }
}

final _challenge = OtpChallenge(
  phone: '+46700000000',
  requestId: 'r1',
  sessionId: 's1',
  expiresAt: DateTime.now().add(const Duration(minutes: 5)),
  retryAfter: Duration.zero,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Pumps until [work] has ended.
  Future<void> done(WidgetTester tester, Future<void> work) async {
    var ended = false;
    unawaited(work.whenComplete(() => ended = true));
    for (var i = 0; i < 50 && !ended; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(ended, isTrue);
  }

  Future<void> fillAndTick(WidgetTester tester, _World world) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: SignIn(controller: world.auth, legal: world.legal),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byType(TextField).first, '700000000');
    final consent = find.byKey(const ValueKey('auth-consent'));
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pump();
  }

  Future<void> goOn(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('ticked and signed in: the server gets exactly the version the '
      'page could open at the tick', (tester) async {
    final world = _World();
    await done(tester, world.legal.load(start: true));
    await fillAndTick(tester, world);
    // Published after the tick, read before Continue.
    world.version = 4;
    await done(tester, world.legal.load());
    await goOn(tester);
    expect(world.accepts, isEmpty, reason: 'nobody is signed in yet');
    await done(tester, world.enterCode());
    expect(world.accepts, [
      {'country': 'SE', 'version': 3},
    ]);
    expect(world.acceptTokens.single, 'Bearer ${_token('rider-a')}');
    await tester.pumpWidget(const SizedBox());
    world.legal.dispose();
  });

  testWidgets('no terms could be opened: nothing is made up', (tester) async {
    final world = _World()..legalDown = true;
    await done(tester, world.legal.load(start: true));
    await fillAndTick(tester, world);
    // Readable only after the tick.
    world.legalDown = false;
    await done(tester, world.legal.load());
    await goOn(tester);
    await done(tester, world.enterCode());
    expect(world.accepts, isEmpty);
    await tester.pumpWidget(const SizedBox());
    world.legal.dispose();
  });

  testWidgets('unticked and ticked again: the version of the last tick', (
    tester,
  ) async {
    final world = _World();
    await done(tester, world.legal.load(start: true));
    await fillAndTick(tester, world);
    world.version = 4;
    await done(tester, world.legal.load());
    final consent = find.byKey(const ValueKey('auth-consent'));
    await tester.tap(consent);
    await tester.pump();
    await tester.tap(consent);
    await tester.pump();
    await goOn(tester);
    await done(tester, world.enterCode());
    expect(world.accepts.single['version'], 4);
    await tester.pumpWidget(const SizedBox());
    world.legal.dispose();
  });

  testWidgets('a failed call is sent again while the app stays open', (
    tester,
  ) async {
    final world = _World();
    await done(tester, world.legal.load(start: true));
    await done(tester, TermsTickStore.ticked(world.legal.tickNow()));
    world.acceptStatus = 503;
    await done(tester, world.enterCode());
    expect(world.accepts, hasLength(1));
    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(world.accepts, hasLength(2));
    world.acceptStatus = 204;
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(world.accepts, hasLength(3));
    await tester.pump(const Duration(minutes: 30));
    expect(world.accepts, hasLength(3));
    world.legal.dispose();
  });

  testWidgets('only drafts to open (version 0): no yes is kept or sent', (
    tester,
  ) async {
    final world = _World()..version = 0;
    await done(tester, world.legal.load(start: true));
    await fillAndTick(tester, world);
    await goOn(tester);
    await done(tester, world.enterCode());
    await done(tester, world.restart());
    await done(tester, world.legal.sendTick());
    await tester.pump(const Duration(minutes: 30));
    expect(world.accepts, isEmpty);
    expect(world.legal.mustAccept, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(TermsTickStore.tickedKey), isNull);
    expect(prefs.getString(TermsTickStore.keptKey), isNull);
    await tester.pumpWidget(const SizedBox());
    world.legal.dispose();
  });

  test('drafts at one sign-in, published terms at the next: that yes is '
      'sent', () async {
    final world = _World()..version = 0;
    await world.legal.load(start: true);
    await TermsTickStore.ticked(world.legal.tickNow());
    await world.enterCode();
    await world.signOut();
    world.version = 1;
    await world.legal.load();
    await TermsTickStore.ticked(world.legal.tickNow());
    await world.enterCode();
    expect(world.accepts, [
      {'country': 'SE', 'version': 1},
    ]);
    world.legal.dispose();
  });

  testWidgets('refused for good (400): sent once, then never again', (
    tester,
  ) async {
    final world = _World()..acceptStatus = 400;
    await done(tester, world.legal.load(start: true));
    await done(tester, TermsTickStore.ticked(world.legal.tickNow()));
    await done(tester, world.enterCode());
    expect(world.accepts, hasLength(1));
    await tester.pump(const Duration(minutes: 30));
    // The app comes back; the app starts again.
    await done(tester, world.legal.sendTick());
    await done(tester, world.restart());
    await tester.pump(const Duration(minutes: 30));
    expect(world.accepts, hasLength(1));
    expect(world.legal.mustAccept, isFalse);
    world.legal.dispose();
  });

  group('kept until the server has it', () {
    late _World world;
    setUp(() async {
      world = _World();
      await world.legal.load(start: true);
      await TermsTickStore.ticked(world.legal.tickNow());
    });
    tearDown(() => world.legal.dispose());

    test('a failed call is sent again at the next start, then never', () async {
      world.acceptStatus = 503;
      await world.enterCode();
      expect(world.accepts, hasLength(1));
      // New terms meanwhile: the kept record still says what was ticked.
      world.version = 4;
      world.acceptStatus = 204;
      await world.restart();
      expect(world.accepts, hasLength(2));
      expect(world.accepts.last, {'country': 'SE', 'version': 3});
      expect(world.acceptKeys.toSet(), hasLength(1), reason: 'same request');
      await world.restart();
      await world.legal.sendTick();
      expect(world.accepts, hasLength(2));
    });

    test('a failed call is sent again when the app is online again', () async {
      world.acceptStatus = 503;
      await world.enterCode();
      world.acceptStatus = 204;
      await world.legal.sendTick();
      await world.legal.sendTick();
      expect(world.accepts, hasLength(2));
    });

    test('the app stopped before the sign-in ended: sent at the next '
        'start', () async {
      await world.tokens.save(access: _token('rider-a'), refresh: 'r');
      await world.restart();
      expect(world.accepts, hasLength(1));
    });

    test('two calls at once send one', () async {
      await world.auth.verifyOtp(challenge: _challenge, code: '1234');
      world.legal.signedIn();
      await Future.wait([
        world.legal.sendTick(first: true),
        world.legal.sendTick(),
      ]);
      expect(world.accepts, hasLength(1));
    });

    test('the same account and version is sent once, also after a new '
        'sign-in', () async {
      await world.enterCode();
      await world.signOut();
      await TermsTickStore.ticked(world.legal.tickNow());
      await world.enterCode();
      expect(world.accepts, hasLength(1));
      // A newer version is a new yes.
      await world.signOut();
      world.version = 4;
      await world.legal.load();
      await TermsTickStore.ticked(world.legal.tickNow());
      await world.enterCode();
      expect(world.accepts.map((a) => a['version']), [3, 4]);
    });

    test('an unsent record waits for its own account', () async {
      world.acceptStatus = 503;
      await world.enterCode();
      await world.signOut();
      world.acceptStatus = 204;
      await TermsTickStore.ticked(null);
      await world.enterCode();
      expect(world.accepts, hasLength(2));
    });

    test('another account never sends it, and it is gone', () async {
      world.acceptStatus = 503;
      await world.enterCode();
      await world.signOut();
      world
        ..acceptStatus = 204
        ..rider = 'rider-b';
      await TermsTickStore.ticked(null);
      await world.enterCode();
      expect(world.accepts, hasLength(1));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(TermsTickStore.keptKey), isNull);
    });

    test(
      'newer terms are live: the record goes and "New terms" asks',
      () async {
        world
          ..version = 4
          ..reacceptFrom = 4
          ..acceptStatus = 409;
        await world.enterCode();
        expect(world.accepts, hasLength(1));
        expect(world.legal.toAccept?.version, 4);
        world.acceptStatus = 204;
        await world.legal.sendTick();
        expect(world.accepts, hasLength(1), reason: 'the old one is gone');
        expect(await world.legal.accept(), isTrue);
        expect(world.accepts.last['version'], 4);
        expect(world.legal.mustAccept, isFalse);
      },
    );

    test('newer terms without a new yes: nothing is asked', () async {
      world
        ..version = 4
        ..acceptStatus = 409;
      await world.enterCode();
      expect(world.legal.mustAccept, isFalse);
    });

    test('terms that need a yes, ticked at sign-in: not asked again', () async {
      world.reacceptFrom = 3;
      await world.legal.load();
      world.legal.dispose();
      world.legal = world.newLegal();
      await world.legal.load(start: true);
      await world.auth.verifyOtp(challenge: _challenge, code: '1234');
      // As startServerReads: in one go, no frame in between.
      world.legal.signedIn();
      final sending = world.legal.sendTick(first: true);
      var asked = world.legal.mustAccept;
      world.legal.addListener(() => asked |= world.legal.mustAccept);
      await sending;
      await world.afterSignIn();
      expect(world.accepts, hasLength(1));
      expect(world.legal.mustAccept, isFalse);
      expect(asked, isFalse);
    });
  });
}
