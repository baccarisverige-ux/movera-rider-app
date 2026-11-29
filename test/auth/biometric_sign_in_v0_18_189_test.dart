import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';

/// Contract v0.18.189 (`contract.json#biometricSignIn`; owner 2026-11-29
/// "Build now", "SMS only the first time to sign in. After Face ID is
/// registered, no SMS is needed again."): written before the code. On main
/// the rider app had no biometric sign-in: every session that ended asked
/// for an SMS code.

class FakeDevice implements BiometricDevice {
  BiometricMethod? has = BiometricMethod.faceId;
  bool answer = true;
  int confirms = 0;
  @override
  Future<BiometricMethod?> method({required bool ios}) async => has;
  @override
  Future<bool> confirm(String reason) async {
    confirms++;
    return answer;
  }
}

class FakeVault implements BiometricVault {
  String? token;
  Exception? readError;
  int reads = 0;
  @override
  Future<void> write(String token, {required String reason}) async =>
      this.token = token;
  @override
  Future<String?> read({required String reason}) async {
    reads++;
    if (readError != null) throw readError!;
    return token;
  }

  @override
  Future<void> delete() async => token = null;
}

class FakePrefs implements BiometricPrefs {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

class World {
  World({this.refreshStatus = 200, this.refreshReason});
  int refreshStatus;
  String? refreshReason;
  final calls = <String>[];
  final bodies = <String, Map<String, dynamic>>{};
  final device = FakeDevice();
  final vault = FakeVault();
  final prefs = FakePrefs();
  // A signed-in rider (the rider ApiClient refuses a call that needs a session without one).
  final tokens = MemoryTokenStore()..save(access: 'a.b.c', refresh: 'rt_0');
  late final api = ApiClient(
    client: MockClient((request) async {
      final path = request.url.path;
      calls.add(path);
      bodies[path] = request.body.isEmpty
          ? {}
          : jsonDecode(request.body) as Map<String, dynamic>;
      Map<String, dynamic> body = {};
      var status = 200;
      if (path.endsWith('/auth/biometric/enroll')) {
        status = 201;
        body = {
          'deviceId': bodies[path]!['deviceId'],
          'biometricToken': 'bt_first',
          'createdAt': '2026-11-29T10:00:00Z',
        };
      } else if (path.endsWith('/auth/biometric/refresh')) {
        status = refreshStatus;
        body = status == 200
            ? {
                'accessToken': 'a.b.c',
                'refreshToken': 'rt_next',
                'expiresIn': 900,
                'actor': 'rider',
                'biometricToken': 'bt_next',
              }
            : {
                'code': 'unauthenticated',
                'message': 'Please sign in with an SMS code.',
                'reason': refreshReason,
              };
      } else if (path.endsWith('/auth/biometric/revoke')) {
        status = 204;
      }
      return http.Response(
        status == 204 ? '' : jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
    }),
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.test.movera.se',
    ),
    tokens: tokens,
  );
  late final bio = BiometricSignIn(
    api: api,
    device: device,
    vault: vault,
    prefs: prefs,
    accessToken: tokens.readAccess,
    platform: TargetPlatform.iOS,
    web: false,
  );
  late final repo = AuthRepository(api: api, tokens: tokens);
  late final auth = AuthController(auth: repo);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
  });
  tearDown(() => L10n.use('en'));

  group('BiometricSignIn', () {
    test(
      'offer: only on iOS / Android with biometrics, not when on, at most 2 times per phone',
      () async {
        final w = World();
        expect(await w.bio.shouldOffer(), isTrue);
        await w.bio.offered();
        expect(await w.bio.shouldOffer(), isTrue);
        await w.bio.offered();
        expect(
          await w.bio.shouldOffer(),
          isFalse,
          reason: 'Inte nu twice: never again (the switch can)',
        );
        final web = BiometricSignIn(
          api: w.api,
          device: w.device,
          vault: FakeVault(),
          prefs: FakePrefs(),
          accessToken: () async => null,
          platform: TargetPlatform.iOS,
          web: true,
        );
        expect(await web.shouldOffer(), isFalse);
        final none = World()..device.has = null;
        expect(await none.bio.shouldOffer(), isFalse);
      },
    );

    test(
      'Ja: the scan, then enrol with a device id, then the token behind biometrics',
      () async {
        final w = World();
        await w.tokens.save(access: 'a.b.c', refresh: 'rt_1');
        expect(await w.bio.enable(reason: 'Logga in på Movera'), isTrue);
        expect(w.device.confirms, 1);
        final body = w.bodies['/api/v1/auth/biometric/enroll']!;
        expect(body['platform'], 'ios');
        expect(body['kind'], 'face');
        expect(body['deviceId'], matches(RegExp(r'^[A-Za-z0-9_-]{16,64}$')));
        expect(w.vault.token, 'bt_first');
        expect(await w.bio.isOn(), isTrue);
        expect(await w.bio.shouldOffer(), isFalse);
      },
    );

    test(
      'a shared phone: an SMS sign-in by ANOTHER account forgets the kept token; the same account keeps it',
      () async {
        String jwt(String sub) =>
            'h.${base64Url.encode(utf8.encode(jsonEncode({'sub': sub}))).replaceAll('=', '')}.s';
        final w = World();
        await w.tokens.save(access: jwt('rdr_A'), refresh: 'rt');
        expect(await w.bio.enable(reason: 'x'), isTrue);
        await w.bio.afterSmsSignIn();
        expect(await w.bio.isOn(), isTrue, reason: 'same account');
        await w.tokens.save(access: jwt('rdr_B'), refresh: 'rt');
        await w.bio.afterSmsSignIn();
        expect(
          await w.bio.isOn(),
          isFalse,
          reason: 'another account never opens with A\'s face',
        );
        expect(w.vault.token, isNull);
      },
    );

    test(
      'a cancelled confirm scan turns nothing on and calls no server',
      () async {
        final w = World()..device.answer = false;
        expect(await w.bio.enable(reason: 'x'), isFalse);
        expect(w.calls, isEmpty);
        expect(await w.bio.isOn(), isFalse);
      },
    );

    test(
      'unlock: no SMS; the new session is saved and the next token kept (single use)',
      () async {
        final w = World();
        await w.bio.enable(reason: 'x');
        final result = await w.auth.unlockWithBiometrics(
          w.bio,
          reason: 'Logga in på Movera',
        );
        expect(result.state, BiometricUnlockState.ok);
        expect(w.bodies['/api/v1/auth/biometric/refresh'], {
          'deviceId': w.bodies['/api/v1/auth/biometric/enroll']!['deviceId'],
          'biometricToken': 'bt_first',
        });
        expect(await w.tokens.readRefresh(), 'rt_next');
        expect(w.vault.token, 'bt_next');
        expect(
          w.calls.where((p) => p.contains('/otp/')),
          isEmpty,
          reason: 'no SMS',
        );
      },
    );

    test('cancel or failed scan: fallback, the token stays', () async {
      final w = World();
      await w.bio.enable(reason: 'x');
      w.vault.readError = const BiometricCancelled();
      expect(
        (await w.bio.unlock(reason: 'x', save: (_) async => Object())).state,
        BiometricUnlockState.cancelled,
      );
      expect(w.vault.token, 'bt_first');
      expect(await w.bio.isOn(), isTrue);
    });

    test('biometrics changed on the phone: the token goes, SMS once', () async {
      final w = World();
      await w.bio.enable(reason: 'x');
      w.vault.readError = const BiometricKeyChanged();
      expect(
        (await w.bio.unlock(reason: 'x', save: (_) async => Object())).state,
        BiometricUnlockState.changed,
      );
      expect(await w.bio.isOn(), isFalse);
    });

    for (final reason in [
      'biometric_revoked',
      'biometric_expired',
      'biometric_disabled',
      'biometric_token_reused',
      'account_suspended',
    ]) {
      test('the server refuses ($reason): the token goes, SMS', () async {
        final w = World(
          refreshStatus: reason == 'account_suspended' ? 403 : 401,
          refreshReason: reason,
        );
        await w.bio.enable(reason: 'x');
        final result = await w.bio.unlock(
          reason: 'x',
          save: (_) async => Object(),
        );
        expect(result.state, BiometricUnlockState.refused);
        expect(result.reason, reason);
        expect(await w.bio.isOn(), isFalse);
        expect(w.vault.token, isNull);
      });
    }

    test('the switch off: revoke on the server, then the token goes', () async {
      final w = World();
      await w.bio.enable(reason: 'x');
      await w.bio.disable();
      expect(w.calls.last, '/api/v1/auth/biometric/revoke');
      expect(await w.bio.isOn(), isFalse);
      expect(w.vault.token, isNull);
    });

    test(
      'the platform errors: a new face (-25300 / invalidated) is changed; a cancel (-128) is cancelled',
      () {
        expect(
          SecureBiometricVault.classify(PlatformException(code: '-25300')),
          isA<BiometricKeyChanged>(),
        );
        expect(
          SecureBiometricVault.classify(
            PlatformException(
              code: 'x',
              message: 'KeyPermanentlyInvalidatedException',
            ),
          ),
          isA<BiometricKeyChanged>(),
        );
        expect(
          SecureBiometricVault.classify(
            PlatformException(code: '-128', message: 'User canceled'),
          ),
          isA<BiometricCancelled>(),
        );
      },
    );
  });

  group('screens (sv)', () {
    Widget host(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

    testWidgets('opt-in sheet: "Använd Face ID nästa gång?", Ja enables', (
      tester,
    ) async {
      final w = World();
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => offerBiometricSignIn(context, service: w.bio),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('Använd Face ID nästa gång?'), findsOneWidget);
      expect(find.text('Logga in utan SMS-kod.'), findsOneWidget);
      expect(find.text('Inte nu'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('Ja'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(await tester.runAsync(w.bio.isOn), isTrue);
    });

    testWidgets(
      'no token: the SMS sign-in at once; no service (demo): the SMS sign-in, no async',
      (tester) async {
        final w = World();
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              signIn: () => const Text('SMS SIGN IN'),
            ),
          ),
        );
        expect(find.text('SMS SIGN IN'), findsOneWidget);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(find.text('SMS SIGN IN'), findsOneWidget);
      },
    );

    testWidgets(
      'a kept token: the scan starts with no tap; success goes straight in',
      (tester) async {
        final w = World();
        await tester.runAsync(() => w.bio.enable(reason: 'x'));
        var entered = 0;
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              service: w.bio,
              signIn: () => const Text('SMS SIGN IN'),
              onSignedIn: (_) async => entered++,
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(w.vault.reads, 1, reason: 'the scan started by itself');
        expect(entered, 1);
        expect(find.text('SMS SIGN IN'), findsNothing);
      },
    );

    testWidgets(
      'a failed scan: "Face ID kändes inte igen", Försök igen and Logga in med SMS',
      (tester) async {
        final w = World();
        await tester.runAsync(() => w.bio.enable(reason: 'x'));
        w.vault.readError = const BiometricCancelled();
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              service: w.bio,
              signIn: () => const Text('SMS SIGN IN'),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(find.text('Face ID kändes inte igen'), findsOneWidget);
        expect(find.text('Försök igen eller använd SMS.'), findsOneWidget);
        expect(find.text('Försök igen'), findsOneWidget);
        await tester.tap(find.text('Logga in med SMS'));
        await tester.pump();
        expect(find.text('SMS SIGN IN'), findsOneWidget);
      },
    );

    testWidgets(
      'the settings row shows "Logga in med Face ID" and switches it off',
      (tester) async {
        final w = World();
        await tester.runAsync(() => w.bio.enable(reason: 'x'));
        await tester.pumpWidget(
          host(Scaffold(body: BiometricSettingRow(service: w.bio))),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(find.text('Logga in med Face ID'), findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(const ValueKey('settings-biometric-switch')),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        expect(await tester.runAsync(w.bio.isOn), isFalse);
      },
    );

    test('the texts are the contract\'s, in sv / fr / en', () {
      final contract =
          jsonDecode(File('contracts/contract.json').readAsStringSync())
              as Map<String, dynamic>;
      final texts =
          (contract['biometricSignIn'] as Map<String, dynamic>)['texts']
              as Map<String, dynamic>;
      for (final lang in ['sv', 'fr', 'en']) {
        L10n.use(lang);
        String t(String key) =>
            (texts[key] as Map<String, dynamic>)[lang] as String;
        expect(
          L10n.current.bioOptInTitle('Face ID'),
          t('optInTitle').replaceAll('{method}', 'Face ID'),
        );
        expect(L10n.current.bioOptInBody, t('optInBody'));
        expect(L10n.current.bioUnlockTitle, t('unlockTitle'));
        expect(
          L10n.current.bioFailTitle('Face ID'),
          t('failTitle').replaceAll('{method}', 'Face ID'),
        );
        expect(L10n.current.bioFailBody, t('failBody'));
        expect(L10n.current.bioUseSms, t('useSms'));
        expect(L10n.current.bioRetry, t('retry'));
        expect(
          L10n.current.bioSettingRow('Face ID'),
          t('settingRow').replaceAll('{method}', 'Face ID'),
        );
        expect(
          L10n.current.bioChangedBody('Face ID'),
          t('changedBody').replaceAll('{method}', 'Face ID'),
        );
        expect(
          L10n.current.bioRevokedBody('Face ID'),
          t('revokedBody').replaceAll('{method}', 'Face ID'),
        );
        expect(L10n.current.bioSystemReason, t('systemReason'));
      }
      expect(
        File('ios/Runner/Info.plist').readAsStringSync(),
        contains(
          ((contract['biometricSignIn'] as Map)['iosUsage'] as Map)['rider'],
        ),
      );
    });
  });
}
