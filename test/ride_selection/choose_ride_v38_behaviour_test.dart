// RIDER-CHOOSE-RIDE-V38, owner checks ("U only change to new size and
// design"): the sheet behaves as on main 5ad02faa. These tests use only
// keys that exist on main and pass there too (run on main before v38).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Finder tile(String id) => find.byKey(ValueKey('select-ride-tile-$id'));
  final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
  // Owner (final): no LOW card over the list; at LOW the chosen ride is its
  // own row in the list, drawn on the pay card, and the only row shown.
  void shownAtLow(WidgetTester tester, String id) {
    expect(v38ListTile(id), findsOneWidget);
    expect(v38RowsSeen(tester), [id]);
    expect(
      tester.getRect(v38ListTile(id)).bottom,
      closeTo(v38FrameLine(tester), 0.5),
    );
  }

  bool chosen(WidgetTester tester, String id) =>
      tester
          .getSemantics(tile(id))
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull() ==
      true;

  String bookLabel(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('select-ride-book')),
          matching: find.byType(Text),
        ),
      )
      .data!;

  testWidgets('(1) drag, fling and release in between land on a stop', (
    tester,
  ) async {
    await pumpV38(tester);
    final sheet = v38Sheet(tester);
    final stops = [
      sheet.minChildSize * 874,
      sheet.snapSizes!.first * 874,
      sheet.maxChildSize * 874,
    ];
    bool onStop() => stops.any((s) => (v38SheetPixels(tester) - s).abs() < 1);
    // Fling up from MIDDLE: FULL.
    await tester.fling(handle, const Offset(0, -200), 1500);
    await v38Frames(tester, 10);
    expect(v38SheetPixels(tester), closeTo(stops[2], 1));
    // Fling down from FULL: one stop, MIDDLE.
    await tester.fling(handle, const Offset(0, 120), 1500);
    await v38Frames(tester, 10);
    expect(v38SheetPixels(tester), closeTo(stops[1], 1));
    // Slow drag released between stops: the nearest stop.
    await tester.drag(handle, const Offset(0, 60));
    await v38Frames(tester, 10);
    expect(onStop(), isTrue);
    await v38Close(tester);
  });

  testWidgets('(2) a lower card chosen, then LOW: that card shows at LOW and '
      'the Book button names it', (tester) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'full');
    final list = find.byKey(const ValueKey('select-ride-list'));
    await tester.scrollUntilVisible(
      tile('wheelchair'),
      300,
      scrollable: find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(tile('wheelchair'));
    // Owner 2026-12-10: the Select name rolls in (0.25 s) before it reads.
    await v38Frames(tester, 6);
    expect(chosen(tester, 'wheelchair'), isTrue);
    final label = bookLabel(tester);
    await v38JumpTo(tester, 'low');
    shownAtLow(tester, 'wheelchair');
    expect(bookLabel(tester), label);
    await v38Close(tester);
  });

  // CHOOSE-RIDE-REDESIGN R-5 (deliberate, was: the list scroll is kept):
  // opening from LOW shows the list from its top.
  testWidgets('(3) back up from LOW: the list starts at its top and the card '
      'stays chosen', (tester) async {
    await pumpV38(tester);
    await v38JumpTo(tester, 'full');
    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('select-ride-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      tile('wheelchair'),
      300,
      scrollable: scrollable,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(tile('wheelchair'));
    await v38Frames(tester, 3);
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );
    await v38JumpTo(tester, 'low');
    await v38JumpTo(tester, 'full');
    // From its top, and only as much lower as the chosen car needs to be seen
    // whole (owner 2026-12-23: the same way back).
    expect(
      tester.getRect(v38ListTile('wheelchair')).bottom,
      // (3.3 more: the frame's foot of the low stop, still on when the list
      // takes its place.)
      inInclusiveRange(v38FrameLine(tester) - 4, v38FrameLine(tester) + 1.5),
    );
    expect(chosen(tester, 'wheelchair'), isTrue);
    await v38Close(tester);
  });

  testWidgets('(4) a card chosen while the sheet moves is the chosen ride', (
    tester,
  ) async {
    await pumpV38(tester);
    await tester.tap(handle); // MIDDLE -> FULL, 300 ms
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(tile('comfort'), warnIfMissed: false);
    await v38Frames(tester, 10);
    expect(chosen(tester, 'comfort'), isTrue);
    await v38JumpTo(tester, 'low');
    shownAtLow(tester, 'comfort');
    await v38Close(tester);
  });
}
