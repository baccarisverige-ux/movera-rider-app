import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

/// RIDER-CHOOSE-RIDE-V38 goldens (Fable fix 7): LOW, MIDDLE and FULL on
/// three phones, without and with the promo (a test-only quote discount),
/// plus one with a debt line. The step 0 proof (move-only, pixel diff 0
/// against main 5ad02faa) was made by this file at commit dfe2bf25; its
/// images stay in goldens/choose_ride_step0_*.png (Rule 21).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const phones = <(String, Size, double, double)>[
    ('402x874', Size(402, 874), 62, 34),
    ('390x844', Size(390, 844), 47, 34),
    ('320x568', Size(320, 568), 0, 0),
  ];
  const stops = ['low', 'middle', 'full'];

  for (final (name, size, top, bottom) in phones) {
    for (final promo in [false, true]) {
      for (final stop in stops) {
        final file = 'choose_ride_v38_${name}_$stop${promo ? '_promo' : ''}';
        testWidgets('v38 golden @ $name, $stop${promo ? ', promo' : ''}', (
          tester,
        ) async {
          await pumpV38(
            tester,
            size: size,
            top: top,
            bottom: bottom,
            promotion: promo,
            quotes: V38DemoQuotes(discountMinor: promo ? 2900 : 0),
          );
          await v38JumpTo(tester, stop);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(v38Shot),
            matchesGoldenFile('goldens/$file.png'),
          );
          await v38Close(tester);
        });
      }
    }
  }

  testWidgets('v38 golden @ 402x874, low, a debt line', (tester) async {
    await pumpV38(tester, quotes: V38DemoQuotes(debtMinor: 4500));
    await v38JumpTo(tester, 'low');
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('goldens/choose_ride_v38_402x874_low_debt.png'),
    );
    await v38Close(tester);
  });
}
