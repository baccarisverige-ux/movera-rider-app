import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Fable review round 3 (2026-12-02), written before the fixes.
class _Store extends Fake implements FlutterSecureStorage {
  final calls = <String>[];
  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => calls.add('delete');
  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => calls.add('write');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('movera/biometric_vault');
  final calls = <MethodCall>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
    SignedOutNotice.clear();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return call.method == 'confirm' ? true : null;
        });
  });
  tearDown(() {
    SignedOutNotice.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
  Future<void> settle(WidgetTester tester) async {
    for (var k = 0; k < 4; k++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
  }

  test(
    'A-B1 (iOS): the next token is written by delete then add, so the Keychain never asks for a 2nd scan',
    () async {
      final store = _Store();
      await SecureBiometricVault(storage: store).write('bt_2', reason: 'x');
      expect(store.calls, ['delete', 'write']);
    },
  );

  test(
    'S-B2: an unreadable store never makes a new device id (no enrol, no new id)',
    () async {
      final w = World();
      w.prefs.broken = true;
      expect(await w.bio.enable(reason: 'x'), isFalse);
      expect(w.calls, isNot(contains('/api/v1/auth/biometric/enroll')));
      expect(w.prefs.values.containsKey('movera_bio_device_id'), isFalse);
    },
  );

  test(
    'item 23: on Android the enrol scan is the strong-only system prompt (not local_auth)',
    () async {
      final w = World();
      final android = BiometricSignIn(
        api: w.api,
        device: w.device,
        vault: AndroidKeystoreVault(),
        prefs: w.prefs,
        accessToken: w.tokens.readAccess,
        platform: TargetPlatform.android,
        web: false,
      );
      expect(await android.enable(reason: 'x'), isTrue);
      expect(w.device.confirms, 0);
      expect(calls.map((c) => c.method), ['confirm', 'enrol']);
    },
  );

  test(
    'item 25: the next token not kept after a sign-in: Face ID ends here AND on the server',
    () async {
      final w = World();
      await w.bio.enable(reason: 'x');
      w.vault.writeError = const BiometricCancelled();
      final result = await w.bio.unlock(reason: 'x', save: (_) async => 'ok');
      expect(result.state, BiometricUnlockState.ok);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await w.bio.isOn(), isFalse);
      expect(w.calls, contains('/api/v1/auth/biometric/revoke'));
    },
  );

  for (final kind in ['lockout', 'unavailable']) {
    testWidgets('item 24: a $kind scan stays on the screen with a line', (
      tester,
    ) async {
      final w = World();
      await tester.runAsync(() => w.bio.enable(reason: 'x'));
      w.prefs.values['movera_bio_auto_scan'] = '0';
      w.vault.readError = BiometricCancelled(kind);
      SignedOutNotice.sessionRefused('session_expired');
      await tester.pumpWidget(
        host(
          BiometricUnlockGate(
            auth: w.auth,
            service: w.bio,
            signIn: (q) => Scaffold(
              body: q == null ? const Text('TODAY') : q.block(() {}),
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pumpAndSettle();
      expect(
        find.text(
          kind == 'lockout'
              ? 'Face ID är låst. Försök igen om en stund eller välj Annan metod.'
              : 'Face ID fungerar inte just nu. Välj Annan metod.',
        ),
        findsOneWidget,
      );
      expect(await tester.runAsync(w.bio.isOn), isTrue);
    });
  }

  testWidgets('item 27: a spinner while the phone store is read', (
    tester,
  ) async {
    final w = World();
    await tester.runAsync(() => w.bio.enable(reason: 'x'));
    await tester.pumpWidget(
      host(
        BiometricUnlockGate(
          auth: w.auth,
          service: w.bio,
          signIn: (q) =>
              Scaffold(body: q == null ? const Text('TODAY') : q.block(() {})),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('bio-quick-loading')), findsOneWidget);
  });

  testWidgets(
    'item 28: the switch row is hidden when the country has Face ID off; a failed turn-on says so',
    (tester) async {
      final w = World();
      w.prefs.values['movera_bio_country_on'] = '0';
      await tester.pumpWidget(
        host(Scaffold(body: BiometricSettingRow(service: w.bio))),
      );
      await settle(tester);
      expect(find.byKey(const ValueKey('settings-biometric')), findsNothing);
      w.prefs.values['movera_bio_country_on'] = '1';
      w.device.answer = false;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        host(Scaffold(body: BiometricSettingRow(service: w.bio))),
      );
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(const ValueKey('settings-biometric-switch')),
        );
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pump();
      expect(
        find.text('Det gick inte att slå på Face ID. Försök igen.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'item 29: the choice screen never covers another screen (an active trip)',
    (tester) async {
      final w = World();
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('HOME')),
        ),
      );
      final homeContext = tester.element(find.text('HOME'));
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('TRIP')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => askBiometricOnOpen(homeContext, service: w.bio),
      );
      await tester.pumpAndSettle();
      expect(find.text('TRIP'), findsOneWidget);
      expect(find.byKey(const ValueKey('bio-choice')), findsNothing);
      expect(
        await tester.runAsync(w.bio.shouldAskOnOpen),
        isTrue,
        reason: 'not used up: asked later on Home',
      );
    },
  );

  // Fable round 4 (item 6), written before the fix.
  testWidgets('round 4: a failed vault read stays with a line', (tester) async {
    final w = World();
    await tester.runAsync(() => w.bio.enable(reason: 'x'));
    w.prefs.values['movera_bio_auto_scan'] = '0';
    w.vault.readError = const BiometricCancelled('failed');
    SignedOutNotice.sessionRefused('session_expired');
    await tester.pumpWidget(
      host(
        BiometricUnlockGate(
          auth: w.auth,
          service: w.bio,
          onSignedIn: (_) async {},
          signIn: (q) =>
              Scaffold(body: q == null ? const Text('TODAY') : q.block(() {})),
        ),
      ),
    );
    await settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Det gick inte att öppna Face ID. Försök igen eller välj Annan metod.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'round 4: a spinner while a cancelled sign-in finishes before the next one',
    (tester) async {
      final w = World();
      await tester.runAsync(() => w.bio.enable(reason: 'x'));
      w.prefs.values['movera_bio_auto_scan'] = '0';
      w.refreshHold = Completer<void>();
      SignedOutNotice.sessionRefused('session_expired');
      await tester.pumpWidget(
        host(
          BiometricUnlockGate(
            auth: w.auth,
            service: w.bio,
            onSignedIn: (_) async {},
            signIn: (q) => Scaffold(
              body: q == null ? const Text('TODAY') : q.block(() {}),
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bio-signing-in-cancel')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('bio-signing-in')),
        findsOneWidget,
        reason: 'waiting for the cancelled one',
      );
      await tester.runAsync(() async {
        w.refreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
    },
  );

  // Fable round 5: the sign-in screen gone while the server answers (cancelled line: !mounted) opens no session; the
  // next token is still kept.
  testWidgets(
    'round 5: the screen gone before the answer: no session, the next token kept',
    (tester) async {
      final w = World();
      await tester.runAsync(() => w.bio.enable(reason: 'x'));
      w.prefs.values['movera_bio_auto_scan'] = '0';
      w.refreshHold = Completer<void>();
      var entered = 0;
      SignedOutNotice.sessionRefused('session_expired');
      await tester.pumpWidget(
        host(
          BiometricUnlockGate(
            auth: w.auth,
            service: w.bio,
            onSignedIn: (_) async => entered++,
            signIn: (q) => Scaffold(
              body: q == null ? const Text('TODAY') : q.block(() {}),
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pumpWidget(const SizedBox());
      final refreshBefore = await tester.runAsync(w.tokens.readRefresh);
      await tester.runAsync(() async {
        w.refreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      expect(entered, 0);
      expect(
        await tester.runAsync(w.tokens.readRefresh),
        refreshBefore,
        reason: 'no session saved',
      );
      expect(w.vault.token, 'bt_next');
    },
  );
}
