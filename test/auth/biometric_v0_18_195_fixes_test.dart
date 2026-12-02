import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Contract v0.18.195 (job 0.18.189, `contract.json#biometricSignIn`):
/// written before the code.
/// - Revoke fix 2 (owner 2026-12-02, `apps.endedByMovera`): a session ended
///   by Movera still offered Face ID (the server then refused it), and a 429
///   on the refresh deleted the token.
/// - Owner 2026-12-02 final design (mockups v3 + the choice screen): today's
///   sign-in screen with the Face ID block (Välkommen tillbaka, Logga in med
///   Face ID, Annan metod; no scan by itself), the Face ID choice screen
///   after the first SMS sign-in and once for a rider already signed in,
///   the admin's askScreen switch, the status report and the push tap.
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

  /// Today's sign-in screen stand-in: the Face ID block, or today's block
  /// with the small way back at the bottom.
  Widget today(BiometricQuick? quick) => _Today(quick: quick);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  group('revoke fix 2: a session ended by Movera goes straight to SMS', () {
    for (final reason in [
      'signed_out_by_movera',
      'session_ended',
      'refresh_token_reused',
      null,
    ]) {
      testWidgets('401 $reason: no Face ID block, the token goes, SMS', (
        tester,
      ) async {
        final w = World();
        await tester.runAsync(() => w.bio.enable(reason: 'x'));
        SignedOutNotice.sessionRefused(reason);
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(auth: w.auth, service: w.bio, signIn: today),
          ),
        );
        await settle(tester);
        expect(w.vault.reads, 0, reason: 'never a scan the server refuses');
        expect(find.text('TODAY BLOCK'), findsOneWidget);
        expect(find.text('Välkommen tillbaka'), findsNothing);
        expect(await tester.runAsync(w.bio.isOn), isFalse);
      });
    }

    for (final status in [408, 429]) {
      test('refresh $status is not a refusal: the token stays', () async {
        final w = World(refreshStatus: status, refreshReason: 'busy');
        await w.bio.enable(reason: 'x');
        final result = await w.bio.unlock(reason: 'x', save: (s) async => s);
        expect(result.state, BiometricUnlockState.offline);
        expect(await w.bio.isOn(), isTrue);
      });
    }

    for (final status in [401, 403, 404, 410]) {
      test('refresh $status: final, the token goes', () async {
        final w = World(
          refreshStatus: status,
          refreshReason: 'biometric_revoked',
        );
        await w.bio.enable(reason: 'x');
        final result = await w.bio.unlock(reason: 'x', save: (s) async => s);
        expect(result.state, BiometricUnlockState.refused);
        expect(await w.bio.isOn(), isFalse);
      });
    }
  });

  group('the Face ID block on today\'s sign-in screen (mockup v3)', () {
    testWidgets(
      'kept token, autoScan off (admin): Välkommen tillbaka + masked number; no scan by itself; the button scans and goes in',
      (tester) async {
        final w = World();
        await tester.runAsync(() async {
          await w.bio.rememberPhone('+46701234567');
          await w.bio.enable(reason: 'x');
        });
        // autoScan off (owner 2026-12-02: on by default).
        w.prefs.values['movera_bio_auto_scan'] = '0';
        SignedOutNotice.sessionRefused('session_expired');
        var entered = 0;
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              service: w.bio,
              signIn: today,
              onSignedIn: (_) async => entered++,
            ),
          ),
        );
        await settle(tester);
        expect(find.text('Välkommen tillbaka'), findsOneWidget);
        expect(find.text('+46 70 *** ** 67'), findsOneWidget);
        expect(find.text('Logga in med Face ID'), findsOneWidget);
        expect(find.text('Annan metod'), findsOneWidget);
        expect(w.vault.reads, 0, reason: 'no scan starts by itself');
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump();
        expect(w.vault.reads, 1);
        expect(entered, 1);
      },
    );

    testWidgets('a cancelled scan stays on the Face ID block', (tester) async {
      final w = World();
      await tester.runAsync(() => w.bio.enable(reason: 'x'));
      w.vault.readError = const BiometricCancelled();
      await tester.pumpWidget(
        host(BiometricUnlockGate(auth: w.auth, service: w.bio, signIn: today)),
      );
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.text('Välkommen tillbaka'), findsOneWidget);
      expect(await tester.runAsync(w.bio.isOn), isTrue);
    });

    testWidgets(
      'Annan metod: today\'s block, with a small "Logga in med Face ID" back',
      (tester) async {
        final w = World();
        await tester.runAsync(() => w.bio.enable(reason: 'x'));
        w.prefs.values['movera_bio_auto_scan'] = '0';
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(auth: w.auth, service: w.bio, signIn: today),
          ),
        );
        await settle(tester);
        await tester.tap(find.text('Annan metod'));
        await tester.pumpAndSettle();
        expect(find.text('TODAY BLOCK'), findsOneWidget);
        expect(find.byKey(const ValueKey('bio-back-to-quick')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('bio-back-to-quick')));
        await tester.pumpAndSettle();
        expect(find.text('Välkommen tillbaka'), findsOneWidget);
      },
    );

    testWidgets('no token: today\'s sign-in at once', (tester) async {
      final w = World();
      await tester.pumpWidget(
        host(BiometricUnlockGate(auth: w.auth, service: w.bio, signIn: today)),
      );
      await settle(tester);
      expect(find.text('TODAY BLOCK'), findsOneWidget);
      expect(find.byKey(const ValueKey('bio-back-to-quick')), findsNothing);
    });

    test('the masked number: +46 70 *** ** 67', () {
      expect(BiometricSignIn.maskPhone('+46701234567'), '+46 70 *** ** 67');
      expect(BiometricSignIn.maskPhone('+33612345678'), '+33 61 *** ** 78');
      expect(BiometricSignIn.maskPhone('0701234567'), isNull);
    });
  });

  group('the Face ID choice screen once for a rider already signed in', () {
    Future<void> openHome(WidgetTester tester, World w) async {
      await tester.pumpWidget(
        host(
          BiometricAskOnOpen(
            service: w.bio,
            child: const Scaffold(body: Text('HOME')),
          ),
        ),
      );
      await settle(tester);
      await settle(tester);
    }

    testWidgets(
      'the screen: Tillbaka, title, text, privacy link, two cards, later link; once only',
      (tester) async {
        final w = World();
        await openHome(tester, w);
        expect(find.byKey(const ValueKey('bio-choice')), findsOneWidget);
        expect(find.text('‹ Tillbaka'), findsOneWidget);
        expect(find.text('Logga in med Face ID'), findsOneWidget);
        expect(
          find.text(
            'Logga in i Movera snabbare och säkrare, utan SMS-kod. Ditt ansikte sparas aldrig hos Movera, det stannar på telefonen.',
          ),
          findsOneWidget,
        );
        expect(find.text('Om Face ID och integritet…'), findsOneWidget);
        expect(find.text('Använd Face ID'), findsOneWidget);
        expect(find.text('Logga in utan SMS-kod.'), findsOneWidget);
        expect(find.text('Använd inte Face ID'), findsOneWidget);
        expect(
          find.text('Du kan aktivera det senare i Inställningar.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('bio-choice-privacy')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('bio-choice-privacy-text')),
          findsOneWidget,
        );
        await tester.tap(find.text('Tillbaka').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('bio-choice-back')));
        await tester.pumpAndSettle();
        expect(find.text('HOME'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await openHome(tester, w);
        expect(find.byKey(const ValueKey('bio-choice')), findsNothing);
      },
    );

    testWidgets('Använd Face ID turns it on', (tester) async {
      final w = World();
      await openHome(tester, w);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-choice-use')));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(await tester.runAsync(w.bio.isOn), isTrue);
    });

    testWidgets(
      'Använd inte Face ID: never again, and the server hears declined',
      (tester) async {
        final w = World();
        await openHome(tester, w);
        await tester.runAsync(() async {
          await tester.tap(find.byKey(const ValueKey('bio-choice-no')));
          await Future<void>.delayed(const Duration(milliseconds: 80));
        });
        await tester.pumpAndSettle();
        expect(await tester.runAsync(w.bio.shouldOffer), isFalse);
        expect(await tester.runAsync(w.bio.shouldAskOnOpen), isFalse);
        expect(w.bodies.entries.last.key, endsWith('/auth/biometric/status'));
        expect(w.bodies.entries.last.value['declined'], isTrue);
      },
    );

    testWidgets('askScreen off (admin): no screen, the status still goes', (
      tester,
    ) async {
      final w = World()..askScreen = false;
      await openHome(tester, w);
      expect(find.byKey(const ValueKey('bio-choice')), findsNothing);
      expect(
        w.calls.where((c) => c.endsWith('/auth/biometric/status')),
        isNotEmpty,
      );
      expect(w.bodies.values.last['capable'], isTrue);
    });

    testWidgets('the push tap opens the choice screen', (tester) async {
      final w = World();
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openBiometricChoiceFromPush(context, service: w.bio),
                child: const Text('push'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('push'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bio-choice')), findsOneWidget);
    });

    test(
      'never when already offered, when on, right after SMS, or with no biometrics',
      () async {
        final a = World();
        await a.bio.offered();
        expect(await a.bio.shouldAskOnOpen(), isFalse);
        final b = World();
        await b.bio.enable(reason: 'x');
        expect(await b.bio.shouldAskOnOpen(), isFalse);
        final c = World();
        c.device.has = null;
        expect(await c.bio.shouldAskOnOpen(), isFalse);
        final d = World();
        await d.bio.afterSmsSignIn();
        expect(await d.bio.shouldAskOnOpen(), isFalse);
        expect(await World().bio.shouldAskOnOpen(), isTrue);
      },
    );
  });

  test('the new texts are the contract\'s, in sv / fr / en', () {
    final contract =
        jsonDecode(File('contracts/contract.json').readAsStringSync())
            as Map<String, dynamic>;
    final t = ((contract['biometricSignIn'] as Map)['texts'] as Map);
    String c(String key, String lang) =>
        ((t[key] as Map)[lang] as String).replaceAll('{method}', 'Face ID');
    for (final lang in ['sv', 'fr', 'en']) {
      L10n.use(lang);
      expect(L10n.current.bioWelcomeBack, c('welcomeBack', lang));
      expect(L10n.current.bioQuickButton('Face ID'), c('quickButton', lang));
      expect(L10n.current.bioOtherMethod, c('otherMethod', lang));
      expect(L10n.current.bioChoiceBack, c('choiceBack', lang));
      expect(L10n.current.bioChoiceBodyFace, c('choiceBodyFace', lang));
      expect(L10n.current.bioChoiceBodyFinger, c('choiceBodyFinger', lang));
      expect(
        L10n.current.bioChoicePrivacyLink('Face ID'),
        c('choicePrivacyLink', lang),
      );
      expect(
        L10n.current.bioChoiceUseTitle('Face ID'),
        c('choiceUseTitle', lang),
      );
      expect(
        L10n.current.bioChoiceNoTitle('Face ID'),
        c('choiceNoTitle', lang),
      );
      expect(L10n.current.bioChoiceNoLine, c('choiceNoLine', lang));
      expect(L10n.current.bioChoiceLater, c('choiceLater', lang));
      expect(L10n.current.bioPrivacyText, c('privacyText', lang));
    }
  });
}

class _Today extends StatefulWidget {
  const _Today({required this.quick});
  final BiometricQuick? quick;
  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> {
  bool _other = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: widget.quick != null && !_other
        ? widget.quick!.block(() => setState(() => _other = true))
        : Column(
            children: [
              const Text('TODAY BLOCK'),
              if (widget.quick != null)
                widget.quick!.back(() => setState(() => _other = false)),
            ],
          ),
  );
}
