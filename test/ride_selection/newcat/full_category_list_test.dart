// NEW-CATEGORIES (Rules plan/NEWCAT-STEPS-S1.md G + I.5): Choose a ride
// with the FULL category list (the 8 seed rows + the 7 new rows) — every
// row shows, the sheet still fits (low stop card above the footer, the last
// row reachable at the full stop), every row is priced (batch pricing) and
// every row shows its arrival time (live ETA).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../choose_ride_v38_harness.dart';

const fullList = [
  'economy',
  'comfort',
  'premium',
  'priority',
  'xl',
  'electric',
  'pet',
  'child_seat',
  'wheelchair',
  'premium_electric',
  'women_for_women',
  'courier',
  'transport',
];

Finder _tile(String id) => find.byKey(ValueKey('select-ride-tile-$id'));

void main() {
  testWidgets('rider_config_lists_all: every row, priced, with its ETA', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      size: const Size(402, 3200),
      ids: fullList,
    );
    await v38JumpTo(tester, 'full');
    await v38Frames(tester, 30);
    expect(selection.rides().map((r) => r.id), fullList);
    for (final id in fullList) {
      expect(_tile(id), findsOneWidget, reason: id);
      expect(selection.authoritativePriceFor(id), isNotNull, reason: id);
      expect(
        find.descendant(
          of: _tile(id),
          matching: find.byKey(ValueKey('select-ride-arrival-$id')),
        ),
        findsOneWidget,
        reason: id,
      );
    }
    expect(tester.takeException(), isNull);
    await v38Close(tester);
  });

  testWidgets('sheet fit on a phone with the full list', (tester) async {
    await pumpV38(tester, ids: fullList);
    await v38JumpTo(tester, 'low');
    final low = v38LowFit(tester);
    // COMBINED-TEST: #778's approved LOW rule (sheet_close_pins_selected_on
    // _pay_line): the chosen card sits ON the pay row, 8 under the footer's
    // clear top, never cut and never over the pay row (was <= footerTop).
    final payTop = tester
        .getRect(find.byKey(const ValueKey('select-ride-payment')))
        .top;
    expect(low.cardBottom, closeTo(payTop, 0.5));
    expect(low.cardBottom, closeTo(low.footerTop + 8, 0.5));
    await v38JumpTo(tester, 'full');
    // The last row scrolls into view above the footer.
    await tester.scrollUntilVisible(
      _tile('transport'),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-sheet')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await v38Frames(tester, 5);
    final footerTop = tester
        .getRect(find.byKey(const ValueKey('select-ride-footer-drag')))
        .top;
    expect(tester.getRect(_tile('transport')).top, lessThan(footerTop));
    expect(tester.takeException(), isNull);
    await v38Close(tester);
  });
}
