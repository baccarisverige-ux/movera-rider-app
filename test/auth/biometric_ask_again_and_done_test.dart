import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Owner 2026-12-02, written before the code:
/// - answer 3 (`contract.json#biometricSignIn.apps.askAgain`): "Ställ in
///   senare" or ‹ Tillbaka asks ONCE more after askAgainDays (admin, default
///   30), then never; "Använd inte Face ID" never asks again.
/// - "Yes, build this" (video-faceid-success-text.mp4): on "Använd Face ID"
///   the big glyph fades out (0 %, 300 ms, its space kept) while the system
///   scan runs; success: "Klart!" + the green line for about 1.5 s, then on;
///   cancel or failure: the glyph comes back, nothing else changes.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
  });

  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openHome(WidgetTester tester, World w) async {
    await tester.pumpWidget(const SizedBox());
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

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.runAsync(() async {
      await tester.tap(find.byKey(ValueKey(key)));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
  }

  final choice = find.byKey(const ValueKey('bio-choice'));

  group('askAgain: "Ställ in senare" / Tillbaka asks once more', () {
    for (final key in ['bio-choice-later', 'bio-choice-back']) {
      testWidgets('$key: again after 30 days, then never', (tester) async {
        final w = World();
        await openHome(tester, w);
        expect(choice, findsOneWidget);
        await tapKey(tester, key);
        expect(find.text('HOME'), findsOneWidget);
        w.now = w.now.add(const Duration(days: 29));
        await openHome(tester, w);
        expect(choice, findsNothing);
        expect(w.bodies.values.last['declined'], isFalse);
        w.now = w.now.add(const Duration(days: 1));
        await openHome(tester, w);
        expect(choice, findsOneWidget);
        await tapKey(tester, key);
        w.now = w.now.add(const Duration(days: 400));
        await openHome(tester, w);
        expect(choice, findsNothing);
        expect(w.bodies.values.last['declined'], isTrue);
      });
    }

    testWidgets('the admin\'s askAgainDays (90) counts', (tester) async {
      final w = World()..askAgainDays = 90;
      await openHome(tester, w);
      await tapKey(tester, 'bio-choice-later');
      w.now = w.now.add(const Duration(days: 30));
      await openHome(tester, w);
      expect(choice, findsNothing);
      w.now = w.now.add(const Duration(days: 60));
      await openHome(tester, w);
      expect(choice, findsOneWidget);
    });

    testWidgets('"Använd inte Face ID": never again', (tester) async {
      final w = World();
      await openHome(tester, w);
      await tapKey(tester, 'bio-choice-no');
      w.now = w.now.add(const Duration(days: 400));
      await openHome(tester, w);
      expect(choice, findsNothing);
    });
  });

  group('the success flow on "Använd Face ID"', () {
    double glyphOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(find.byKey(const ValueKey('bio-choice-glyph')))
        .opacity;

    testWidgets('the glyph fades out, then "Klart!" for 1.5 s, then on', (
      tester,
    ) async {
      final w = World();
      w.device.hold = Completer<bool>();
      await openHome(tester, w);
      final before = tester.getTopLeft(find.text('Logga in med Face ID').first);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-choice-use')));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(glyphOpacity(tester), 0);
      expect(
        tester.getTopLeft(find.text('Logga in med Face ID').first),
        before,
        reason: 'the space stays',
      );
      expect(choice, findsOneWidget);
      await tester.runAsync(() async {
        w.device.hold!.complete(true);
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Klart!'), findsOneWidget);
      expect(
        find.text('Nu loggar du in med bara ditt ansikte.'),
        findsOneWidget,
      );
      expect(choice, findsOneWidget);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1600)),
      );
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(choice, findsNothing);
      expect(find.text('HOME'), findsOneWidget);
      expect(await tester.runAsync(w.bio.isOn), isTrue);
    });

    testWidgets('cancel: the glyph comes back, nothing else changes', (
      tester,
    ) async {
      final w = World();
      w.device.hold = Completer<bool>();
      await openHome(tester, w);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('bio-choice-use')));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(glyphOpacity(tester), 0);
      await tester.runAsync(() async {
        w.device.hold!.complete(false);
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(glyphOpacity(tester), 1);
      expect(find.text('Klart!'), findsNothing);
      expect(choice, findsOneWidget);
      expect(await tester.runAsync(w.bio.isOn), isFalse);
    });

    test('the texts in sv / fr / en', () {
      L10n.use('en');
      expect(L10n.current.bioDoneTitle, 'Done!');
      expect(
        L10n.current.bioDoneBodyFace,
        'Now you sign in with just your face.',
      );
      L10n.use('fr');
      expect(L10n.current.bioDoneTitle, "C'est fait !");
      expect(
        L10n.current.bioDoneBodyFace,
        'Vous vous connectez maintenant avec votre visage.',
      );
    });
  });
}
