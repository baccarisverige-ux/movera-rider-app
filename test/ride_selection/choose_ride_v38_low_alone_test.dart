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
      final low = find.byKey(const ValueKey('select-ride-low-row-drag'));
      expect(find.descendant(of: low, matching: tile), findsOneWidget);
      // The list under it is faded out fully: no neighbour shows.
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: list, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, closeTo(0, 1e-9));
      // The chosen card is fully inside the sheet, above the footer.
      final fit = v38LowFit(tester);
      final sheetTop = tester
          .getRect(find.byKey(const ValueKey('select-ride-sheet-handle')))
          .top;
      expect(tester.getRect(low).top, greaterThan(sheetTop));
      expect(fit.cardBottom, lessThanOrEqualTo(fit.footerTop));
      expect(offset, greaterThan(0));
      // CHOOSE-RIDE-REDESIGN R-5 (deliberate, was: the list kept its
      // offset): opening again shows the list from its top.
      await v38JumpTo(tester, 'full');
      expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
      await v38Close(tester);
    });
  }
}
