import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;

/// CHOOSE-RIDE-REDESIGN R-4 goldens (Rules/plan/JOB1-STEPS-S1.md R-4, fix 7):
/// MIDDLE at 402 pt in sv / en / fr, at 375 pt, and at 402 pt with large
/// text (x 1.3). Badge placement (R-3a) and the 24-char fr badge golden come
/// with the badge sub-step.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  // The rows' arrival times are real digits now (bundled Roboto): pinned.
  setUp(v38PinClock);
  tearDown(v38UnpinClock);
  tearDown(() => debugDisableShadows = true);

  const cases = <(String, Size, double, double, String, double)>[
    ('402x874_en', Size(402, 874), 62, 34, 'en', 1),
    ('402x874_sv', Size(402, 874), 62, 34, 'sv', 1),
    ('402x874_fr', Size(402, 874), 62, 34, 'fr', 1),
    ('375x812_en', Size(375, 812), 50, 34, 'en', 1),
    // R-3b: 375 pt in every language, and large text there too.
    ('375x812_sv', Size(375, 812), 50, 34, 'sv', 1),
    ('375x812_fr', Size(375, 812), 50, 34, 'fr', 1),
    ('375x812_en_text1_3', Size(375, 812), 50, 34, 'en', 1.3),
    ('402x874_en_text1_3', Size(402, 874), 62, 34, 'en', 1.3),
  ];

  for (final (name, size, top, bottom, language, scale) in cases) {
    testWidgets('redesign golden @ $name, middle', (tester) async {
      debugDisableShadows = false;
      await pumpV38(
        tester,
        size: size,
        top: top,
        bottom: bottom,
        language: language,
        textScale: scale,
      );
      await v38JumpTo(tester, 'middle');
      await precacheShownImages(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(v38Shot),
        matchesGoldenFile('goldens/choose_ride_redesign_${name}_middle.png'),
      );
      await v38Close(tester);
      debugDisableShadows = true;
    });
  }
}
