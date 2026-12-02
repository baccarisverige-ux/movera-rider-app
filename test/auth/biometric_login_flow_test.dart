import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Written before the code (contract v0.18.195, `biometricSignIn.apps`):
/// - owner 2026-12-02 "Yes, automatic" (autoScan): the scan starts by itself
///   once the sign-in screen is shown; a cancel stays and never loops.
/// - owner "Blur it" (scanBlur): a white frosted blur while the scan checks.
/// - owner "Yes, build this" (signingIn): after the scan, a green spinner,
///   "Loggar in…" and Avbryt while the server signs in; Avbryt or a server
///   error goes back to the clear screen (the error with a short line).
/// - Fable review 2026-12-02: A2 (iOS -25293 keeps the token), A4 (Apple /
///   Google run the shared-phone guard), A5 (the prompt's cancel button
///   text), A6 (the masked number on every enrol), the x-movera-device header.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
    SignedOutNotice.clear();
  });
  tearDown(SignedOutNotice.clear);

  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  Widget screen(BiometricQuick? quick) => Scaffold(
    body: Column(
      children: [
        const Text('TOP ART'),
        if (quick != null) quick.block(() {}) else const Text('TODAY BLOCK'),
      ],
    ),
  );

  Future<World> keptToken(WidgetTester tester) async {
    final w = World();
    await tester.runAsync(() async {
      await w.bio.rememberPhone('+46701234567');
      await w.bio.enable(reason: 'x');
    });
    w.vault.reads = 0;
    SignedOutNotice.sessionRefused('session_expired');
    return w;
  }

  Future<void> open(
    WidgetTester tester,
    World w, {
    void Function()? entered,
  }) async {
    await tester.pumpWidget(
      host(
        BiometricUnlockGate(
          auth: w.auth,
          service: w.bio,
          signIn: screen,
          onSignedIn: (_) async => entered?.call(),
        ),
      ),
    );
    for (var k = 0; k < 4; k++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
  }

  final blur = find.byKey(const ValueKey('bio-scan-blur'));

  testWidgets('autoScan: the scan starts by itself once; in on success', (
    tester,
  ) async {
    final w = await keptToken(tester);
    var entered = 0;
    await open(tester, w, entered: () => entered++);
    await tester.pumpAndSettle();
    expect(w.vault.reads, 1);
    expect(entered, 1);
  });

  testWidgets(
    'autoScan: a cancel stays on the screen and never loops; the button retries',
    (tester) async {
      final w = await keptToken(tester);
      w.vault.readError = const BiometricCancelled();
      await open(tester, w);
      await tester.pumpAndSettle();
      expect(w.vault.reads, 1);
      expect(find.text('Logga in med Face ID'), findsOneWidget);
      expect(find.text('Annan metod'), findsOneWidget);
      expect(blur, findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(w.vault.reads, 1, reason: 'no loop');
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pumpAndSettle();
      expect(w.vault.reads, 2);
    },
  );

  testWidgets(
    'autoScan off (the admin, kept from the status answer): no scan by itself',
    (tester) async {
      final w = await keptToken(tester);
      w.autoScan = false;
      await tester.runAsync(w.bio.reportStatus);
      await open(tester, w);
      await tester.pumpAndSettle();
      expect(w.vault.reads, 0);
    },
  );

  testWidgets(
    'blur while the scan checks; then "Loggar in…" + Avbryt; Avbryt goes back and the next token is kept',
    (tester) async {
      final w = await keptToken(tester);
      final scan = Completer<void>();
      w.vault.hold = scan;
      w.refreshHold = Completer<void>();
      var entered = 0;
      await open(tester, w, entered: () => entered++);
      expect(blur, findsOneWidget);
      expect(find.text('TOP ART'), findsOneWidget);
      await tester.runAsync(() async {
        scan.complete();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      expect(blur, findsNothing);
      expect(find.byKey(const ValueKey('bio-signing-in')), findsOneWidget);
      expect(find.text('Loggar in…'), findsOneWidget);
      expect(find.text('Avbryt'), findsOneWidget);
      expect(
        find.text('TOP ART'),
        findsOneWidget,
        reason: 'today\'s top stays',
      );
      await tester.tap(find.byKey(const ValueKey('bio-signing-in-cancel')));
      await tester.pump();
      expect(find.byKey(const ValueKey('bio-signing-in')), findsNothing);
      expect(find.text('Logga in med Face ID'), findsOneWidget);
      expect(find.text('Annan metod'), findsOneWidget);
      await tester.runAsync(() async {
        w.refreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(entered, 0, reason: 'cancelled: not signed in');
      expect(
        w.vault.token,
        'bt_next',
        reason: 'the next token is kept, so the old one is never reused',
      );
    },
  );

  testWidgets(
    'B3: Avbryt, then two quick taps: one new sign-in only (the token is never sent twice)',
    (tester) async {
      final w = await keptToken(tester);
      w.refreshHold = Completer<void>();
      await open(tester, w);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bio-signing-in-cancel')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
      await tester.tap(
        find.byKey(const ValueKey('bio-quick-unlock')),
        warnIfMissed: false,
      );
      await tester.runAsync(() async {
        w.refreshHold!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      expect(w.vault.reads, 2, reason: 'the first run and ONE more');
      expect(
        w.calls.where((c) => c.endsWith('/auth/biometric/refresh')).length,
        2,
      );
      expect(
        w.sentTokens.toSet().length,
        w.sentTokens.length,
        reason: 'no token sent twice',
      );
    },
  );

  testWidgets('a server error goes back with a short line; the token stays', (
    tester,
  ) async {
    final w = await keptToken(tester)
      ..refreshStatus = 503;
    await open(tester, w);
    await tester.pumpAndSettle();
    expect(
      find.text('Det gick inte att logga in. Försök igen.'),
      findsOneWidget,
    );
    expect(find.text('Logga in med Face ID'), findsOneWidget);
    expect(await tester.runAsync(w.bio.isOn), isTrue);
  });

  test(
    'A2: iOS -25293 (a failed scan) keeps the token; -25300 is a changed key',
    () {
      expect(
        SecureBiometricVault.classify(PlatformException(code: '-25293')),
        isA<BiometricCancelled>(),
      );
      expect(
        SecureBiometricVault.classify(PlatformException(code: '-25300')),
        isA<BiometricKeyChanged>(),
      );
    },
  );

  test('A5: the Android prompt\'s cancel button is in the app language', () {
    expect(
      SecureBiometricVault.androidOptions('x').biometricPromptNegativeButton,
      'Avbryt',
    );
    L10n.use('fr');
    expect(
      SecureBiometricVault.androidOptions('x').biometricPromptNegativeButton,
      'Annuler',
    );
    L10n.use('en');
    expect(
      SecureBiometricVault.androidOptions('x').biometricPromptNegativeButton,
      'Cancel',
    );
  });

  test(
    'A6: every enrol keeps the masked number (people already signed in too)',
    () async {
      final w = World();
      final bio = w.bioWithPhone(() async => '+46701234567');
      expect(await bio.enable(reason: 'x'), isTrue);
      expect(await bio.maskedPhone(), '+46 70 *** ** 67');
    },
  );

  test('A4: an Apple / Google sign-in runs the shared-phone guard', () async {
    final w = World();
    await w.bio.enable(reason: 'x');
    BiometricSignIn.instance = w.bio;
    addTearDown(() => BiometricSignIn.instance = null);
    await w.auth.afterProviderSignIn();
    expect(
      await w.bio.isOn(),
      isFalse,
      reason: 'another (unknown) account: forgotten',
    );
  });

  test(
    'the install id goes as x-movera-device on the SMS and Apple / Google sign-in only',
    () async {
      final w = World();
      final id = await w.bio.installId();
      expect(ApiClient.installId, id);
      try {
        await w.api.post('/api/v1/auth/otp/verify', body: {});
      } catch (_) {}
      await w.api.put('/api/v1/auth/biometric/status', body: {});
      expect(w.headers['/api/v1/auth/otp/verify']!['x-movera-device'], id);
      expect(
        w.headers['/api/v1/auth/biometric/status']!['x-movera-device'],
        isNull,
      );
    },
  );
}
