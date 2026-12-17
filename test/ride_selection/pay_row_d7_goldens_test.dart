// Payment screens D-7: Choose a ride with the pay row as the owner's
// pictures 6a / 6b / 6e / 6f (Rules mockups/payments-2026-12-15), iPhone
// size 402 × 874, real fonts, at MIDDLE (the pictures' sheet). Plus the
// state the pictures do not show: the Business profile switched OFF (no
// chip, 6a otherwise). Update with `flutter test --update-goldens` only on
// a deliberate change.
//
// Fail-before on the P2c base (3767f27): the golden files do not exist and
// the row is pay row C.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import 'pay_row_d7_harness.dart';
import 'real_fonts.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => debugDisableShadows = true);

  for (final (picture, state, flag) in const [
    ('6a', PayRowState.payInCar, true),
    ('6b', PayRowState.visaBusiness, true),
    ('6e', PayRowState.applePay, true),
    ('6f', PayRowState.creditFirst, true),
    ('6a_business_off', PayRowState.payInCar, false),
  ]) {
    testWidgets('D-7 golden $picture', (tester) async {
      debugDisableShadows = false;
      // The rows show an arrival clock: one fixed time for the picture.
      v38PinClock();
      addTearDown(v38UnpinClock);
      await pumpPayRow(tester, state, businessFlag: flag);
      await v38JumpTo(tester, 'middle');
      await precacheShownImages(tester);
      await v38Frames(tester, 10);
      await expectLater(
        find.byKey(v38Shot),
        matchesGoldenFile('goldens/pay_row_d7_$picture.png'),
      );
      await v38Close(tester);
      debugDisableShadows = true;
    });
  }

  // Fable P2 fix on 6cb8001 (owner rule: match the pictures exactly): with
  // the chip at the picture's size, 6f's line shows whole at 402 pt (real
  // fonts; the default test font is far wider).
  testWidgets('D-7 6f at 402 pt (en): the whole line, no "…"', (tester) async {
    v38PinClock();
    addTearDown(v38UnpinClock);
    await pumpPayRow(tester, PayRowState.creditFirst);
    final line = payRowPart('subline');
    expect(
      tester.widget<Text>(line).data,
      '120,00 kr used first, rest Pay in car',
    );
    final painted = tester.renderObject<RenderParagraph>(
      find.descendant(of: line, matching: find.byType(RichText)),
    );
    expect(painted.didExceedMaxLines, isFalse, reason: 'the line is cut');
    await v38Close(tester);
  });
}
