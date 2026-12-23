import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../../ride_selection/real_fonts.dart';
import 'add_card_fakes.dart';
import 'add_card_stand_in.dart';

/// Job 15 (owner 2026-12-22, picture job-15-approved.png): the grey box of
/// Add card in the three languages, with the real consent text. The card
/// field is the test stand-in (Stripe's native form does not draw here).
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  tearDown(() => L10n.use('en'));

  Future<void> show(
    WidgetTester tester,
    String lang, {
    Size size = const Size(402, 874),
    double textScale = 1,
    double pixels = 1,
  }) async {
    L10n.use(lang);
    tester.view.physicalSize = size * pixels;
    tester.view.devicePixelRatio = pixels;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: CardSetupPage(
            controller: AddFlow(consentText: null).controller(),
            cardInput: standInCardInput,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (lang, title, line) in [
    ('en', 'No money is taken (0 kr)', 'We only check your card.'),
    ('sv', 'Inga pengar dras (0 kr)', 'Vi kontrollerar bara ditt kort.'),
    (
      'fr',
      "Aucun argent n'est prélevé (0 kr)",
      'Nous vérifions seulement votre carte.',
    ),
  ]) {
    testWidgets('golden: $lang, the box with its two lines', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await show(tester, lang, pixels: 2);
      final box = find.byKey(const ValueKey('add-card-zero'));
      for (final text in [title, line]) {
        expect(
          find.descendant(of: box, matching: find.text(text)),
          findsOneWidget,
        );
      }
      await expectLater(
        find.byType(CardSetupPage),
        matchesGoldenFile('../goldens/job15_box_$lang.png'),
      );
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('$lang: 320 wide, text ×1.3: no overflow', (tester) async {
      await show(tester, lang, size: const Size(320, 568), textScale: 1.3);
      expect(tester.takeException(), isNull);
    });
  }
}
