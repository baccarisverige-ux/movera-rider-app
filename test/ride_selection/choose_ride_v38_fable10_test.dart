// RIDER-CHOOSE-RIDE-V38 (Fable NO-GO at b6a46bdc, items 1, 6 and 10): the
// behaviour changes of v38, one test each.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));

  double stopPx(WidgetTester t, String stop, Size size) {
    final s = v38Sheet(t);
    return switch (stop) {
          'low' => s.minChildSize,
          'middle' => s.snapSizes!.first,
          _ => s.maxChildSize,
        } *
        size.height;
  }

  for (final (name, size, top, bottom) in const [
    ('402x874', Size(402, 874), 62.0, 34.0),
    ('390x844', Size(390, 844), 47.0, 34.0),
  ]) {
    testWidgets('$name: from LOW, drag to 80 % and flick up: FULL', (t) async {
      await pumpV38(t, size: size, top: top, bottom: bottom);
      await v38JumpTo(t, 'low');
      final range = stopPx(t, 'full', size) - stopPx(t, 'low', size);
      await t.fling(handle, Offset(0, -0.8 * range), 1500);
      await v38Frames(t, 10);
      expect(v38SheetPixels(t), closeTo(stopPx(t, 'full', size), 1));
      await v38Close(t);
    });

    testWidgets('$name: from FULL, drag to 20 % and flick down: LOW', (
      t,
    ) async {
      await pumpV38(t, size: size, top: top, bottom: bottom);
      await v38JumpTo(t, 'full');
      final range = stopPx(t, 'full', size) - stopPx(t, 'low', size);
      await t.fling(handle, Offset(0, 0.8 * range), 1500);
      await v38Frames(t, 10);
      expect(v38SheetPixels(t), closeTo(stopPx(t, 'low', size), 1));
      await v38Close(t);
    });
  }

  testWidgets('the promo band moves with the sheet in the two-part open', (
    t,
  ) async {
    final split = AnimationController(vsync: const TestVSync(), value: 0.5);
    addTearDown(split.dispose);
    await pumpV38(
      t,
      promotion: true,
      quotes: V38DemoQuotes(discountMinor: 2900),
      split: split,
    );
    double shift(String key) => t
        .widget<Transform>(find.byKey(ValueKey(key)))
        .transform
        .getTranslation()
        .y;
    expect(find.byKey(const ValueKey('select-ride-promotion-line')), findsOne);
    expect(shift('categories-split-sheet'), greaterThan(100));
    expect(
      shift('categories-split-promo'),
      closeTo(shift('categories-split-sheet'), 0.5),
      reason: 'half open: the band is as far down as the sheet',
    );
    split.value = 1;
    await v38Frames(t, 2);
    expect(shift('categories-split-promo'), closeTo(0, 0.5));
    expect(shift('categories-split-sheet'), closeTo(0, 0.5));
    await v38Close(t);
  });

  // Owner after TestFlight 92: with the badge line on the LOW card, the
  // map strip is 100 at large text (x 1.6 and up; was 140) so the card
  // stays whole.
  // New rider design (owner 2027-01-02): the chosen card shows all its lines at LOW, so
  // the strip is 60.
  testWidgets('LOW clamp: the low stop is at most height - top - 60 at '
      'large text', (t) async {
    const size = Size(320, 568);
    await pumpV38(t, size: size, top: 20, bottom: 0, textScale: 2);
    final low = v38Sheet(t).minChildSize * size.height;
    expect(low, lessThanOrEqualTo(size.height - 20 - 60 + 0.5));
    expect(low, greaterThanOrEqualTo(240 - 8 - 0.5));
    await v38Close(t);
  });

  testWidgets('a quote that changes at LOW: the low stop refits the card', (
    t,
  ) async {
    final selection = await pumpV38(t);
    await v38JumpTo(t, 'low');
    final before = v38LowFit(t);
    // Exact-v2 mockup (owner after TestFlight 92): 15 pt above the footer
    // (was 12). Owner after TestFlight 92 (sheet_close_pins_selected_on_
    // pay_line): on the pay row, 8 under the footer's clear top (was 15
    // above it).
    // On the payment line now (owner 2026-12-23, decision 197).
    double payTop() => v38FrameLine(t);
    expect(before.cardBottom, closeTo(payTop(), 0.5));
    final lowBefore = v38SheetPixels(t);
    final quote = await t.runAsync(
      () => V38DemoQuotes(
        debtMinor: 4500,
      ).quote(rideType: 'economy', distanceMeters: 5000),
    );
    selection.adoptQuote('economy', quote!);
    await v38Frames(t, 10);
    final after = v38LowFit(t);
    expect(
      after.cardBottom,
      closeTo(payTop(), 0.5),
      reason: 'the chosen card still sits on the pay row',
    );
    expect(
      v38SheetPixels(t),
      closeTo(v38Sheet(t).minChildSize * 874, 0.5),
      reason: 'the sheet stays on the (new) low stop',
    );
    expect(v38SheetPixels(t), greaterThanOrEqualTo(lowBefore - 0.5));
    await v38Close(t);
  });
}
