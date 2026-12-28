// Owner reference (owner-rec-low-selected-close.mp4): a card low in the
// list chosen, then LOW: only that card shows, fully, with no half of a
// neighbour card; pulled up again the list is where it was.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final id in ['comfort', 'xl', 'wheelchair']) {
    testWidgets('$id chosen, then LOW: alone, fully shown, list hidden', (
      tester,
    ) async {
      await pumpV38(tester);
      await v38JumpTo(tester, 'full');
      final list = find.byKey(const ValueKey('select-ride-list'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      final tile = find.byKey(ValueKey('select-ride-tile-$id'));
      await tester.scrollUntilVisible(tile, 300, scrollable: scrollable);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(tile);
      await v38Frames(tester, 3);
      final offset = tester.state<ScrollableState>(scrollable).position.pixels;
      await v38JumpTo(tester, 'low');
      // Owner (final): the chosen row itself is drawn on the pay card (it
      // swaps places with the rows above it; no card over the list).
      final low = v38ListTile(id);
      expect(low, findsOneWidget);
      // No neighbour shows: only the chosen row is in the visible window.
      expect(v38RowsSeen(tester), [id]);
      // The chosen card is fully inside the sheet, above the footer.
      // Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line):
      // its frame ends on the payment line (owner 2026-12-23); nothing lies
      // over it.
      final fit = v38LowFit(tester);
      final sheetTop = tester
          .getRect(find.byKey(const ValueKey('select-ride-sheet-handle')))
          .top;
      expect(tester.getRect(low).top, greaterThan(sheetTop));
      expect(fit.cardBottom, closeTo(v38FrameLine(tester), 0.5));
      expect(v38FooterTopAlpha(tester), 0);
      expect(offset, greaterThan(0));
      // CHOOSE-RIDE-REDESIGN R-5 (deliberate, was: the list kept its
      // offset): opening again shows the list from its top. Owner 2026-12-23:
      // the same way back, so a car further down is still seen whole: the
      // list stands only as much lower as that needs.
      await v38JumpTo(tester, 'full');
      final pixels = tester.state<ScrollableState>(scrollable).position.pixels;
      final car = tester.getRect(v38ListTile(id));
      expect(car.bottom, lessThanOrEqualTo(v38FrameLine(tester) + 1.5));
      if (pixels > 0) {
        // (3.3 more: the frame's foot of the low stop.)
        expect(car.bottom, greaterThan(v38FrameLine(tester) - 4));
      }
      await v38Close(tester);
    });
  }
}
