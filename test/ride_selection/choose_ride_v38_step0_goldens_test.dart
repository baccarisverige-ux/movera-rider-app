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
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  // Owner 2026-12-07: the pictures show the sheet's real soft shadow
  // (flutter_test draws shadows as solid bands unless this is off). Each
  // test turns it back on before its end (the binding checks it).
  // The rows' arrival times are real digits now (bundled Roboto): pinned.
  setUp(v38PinClock);
  tearDown(v38UnpinClock);
  tearDown(() => debugDisableShadows = true);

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
          debugDisableShadows = false;
          await pumpV38(
            tester,
            size: size,
            top: top,
            bottom: bottom,
            promotion: promo,
            quotes: V38DemoQuotes(discountMinor: promo ? 2900 : 0),
          );
          await v38JumpTo(tester, stop);
          await precacheShownImages(tester);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(v38Shot),
            matchesGoldenFile('goldens/$file.png'),
          );
          await v38Close(tester);
          debugDisableShadows = true;
        });
      }
    }
  }

  testWidgets('v38 golden @ 402x874, low, a debt line', (tester) async {
    debugDisableShadows = false;
    await pumpV38(tester, quotes: V38DemoQuotes(debtMinor: 4500));
    await v38JumpTo(tester, 'low');
    await precacheShownImages(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('goldens/choose_ride_v38_402x874_low_debt.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });
}

/// Fable 3: the car pictures and the Pay-in-car icon decode outside the
/// fake clock; load every shown image for real, then draw again.
Future<void> precacheShownImages(WidgetTester tester) async {
  final images = <(ImageProvider, BuildContext)>[];
  for (final e in find.byType(Image).evaluate()) {
    images.add(((e.widget as Image).image, e));
  }
  for (final e in find.byType(DecoratedBox).evaluate()) {
    final d = (e.widget as DecoratedBox).decoration;
    if (d is BoxDecoration && d.image != null) images.add((d.image!.image, e));
  }
  for (final e in find.byType(Container).evaluate()) {
    final d = (e.widget as Container).decoration;
    if (d is BoxDecoration && d.image != null) images.add((d.image!.image, e));
  }
  await tester.runAsync(() async {
    for (final (image, context) in images) {
      await precacheImage(image, context);
    }
  });
  await v38Frames(tester, 3);
}
