import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/data/provider_token_source.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/biometric_sign_in_v0_18_189_test.dart'
    show FakeDevice, FakePrefs, FakeVault, World;
import 'job19_blocked_server.dart';
import 'job19_support_server.dart';

class _Provider implements ProviderTokenSource {
  @override
  Future<ProviderIdentityToken?> obtain(String provider) async =>
      const ProviderIdentityToken(provider: 'apple', idToken: 'id-1');
}

/// Plan job 19, F2 step 2: a blocked rider signs in to write to support.
/// Against the stand-in server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BlockedServer server;
  late MemoryTokenStore tokens;
  late AuthController auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = BlockedServer();
    tokens = MemoryTokenStore();
    auth = AuthController(
      auth: AuthRepository(api: server.api, tokens: tokens),
      providerTokens: _Provider(),
    );
    addTearDown(() {
      RiderModeration.current.value = RiderModeration.none;
    });
  });

  Future<OtpVerifyResult> sms() => auth.verifyOtp(
    challenge: OtpChallenge(
      phone: '+46700000000',
      requestId: 'req-1',
      sessionId: 'ses-1',
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 5)),
      retryAfter: Duration.zero,
    ),
    code: '1234',
  );

  Future<void> scan() async {
    final prefs = FakePrefs();
    await prefs.write('movera_bio_on', '1');
    final result = await auth.unlockWithBiometrics(
      BiometricSignIn(
        api: server.api,
        device: FakeDevice(),
        vault: FakeVault()..token = 'bio-1',
        prefs: prefs,
        accessToken: tokens.readAccess,
        platform: TargetPlatform.iOS,
        web: false,
      ),
      reason: 'x',
    );
    expect(result.state, BiometricUnlockState.ok);
  }

  final ways = <String, Future<void> Function()>{
    'an SMS code': sms,
    'Apple or Google': () => auth.signIn(provider: 'apple'),
    'the phone scan': scan,
  };

  for (final MapEntry(key: name, value: signIn) in ways.entries) {
    test(
      'with $name: signed in, and the blocked screen is known at once',
      () async {
        await signIn();
        expect(await tokens.readAccess(), 'access-1');
        final shown = RiderModeration.current.value;
        expect(shown.level, ModerationLevel.paused);
        expect(shown.reason, 'Repeated cancellations');
        expect(shown.until, DateTime.utc(2026, 12, 30, 10));
        expect(server.refused, isEmpty);
      },
    );
  }

  test('the phone scan with a server that does not know the field', () async {
    var asked = 0;
    final open = server.guard!;
    server.guard = (request) {
      if (!request.url.path.endsWith('/auth/biometric/refresh')) {
        return open(request);
      }
      asked++;
      if (server.bodyOf(request).containsKey('limitedSession')) {
        return SupportServer.refuse(400, 'invalid_request', 'invalid_body');
      }
      return http.Response(
        jsonEncode({
          'accessToken': 'access-old',
          'refreshToken': 'refresh-old',
          'expiresInSeconds': 900,
          'biometricToken': 'bio-2',
        }),
        200,
      );
    };
    await scan();
    expect(asked, 2);
    expect(await tokens.readAccess(), 'access-old');
    expect(RiderModeration.current.value, RiderModeration.none);
  });

  test('the level cannot be read after a limited sign-in: blocked', () async {
    final open = server.guard!;
    server.guard = (request) => request.url.path.endsWith('/rider/profile')
        ? http.Response('{}', 500)
        : open(request);
    await sms();
    expect(RiderModeration.current.value.blocksRiding, isTrue);
  });

  testWidgets('no Face ID offer after a limited sign-in', (tester) async {
    final world = World();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => offerBiometricSignIn(
              context,
              service: world.bio,
              limited: true,
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('go'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('go'), findsOneWidget);
    expect(await tester.runAsync(world.bio.shouldOffer), isTrue);
  });
}
