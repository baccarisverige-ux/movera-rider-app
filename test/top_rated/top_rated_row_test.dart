// Job 22 (owner 2026-12-23): the white row under the last car of Choose a
// ride, as in job-22-approved-white-line.png with the small arrow of
// job-22-small-arrow.png, and the page it opens.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';

const _row = ValueKey('top-rated-row');
const _ids = ['a', 'b', 'c', 'd', 'e'];

Finder _all(Key key) => find.byKey(key, skipOffstage: false);

Future<void> _toEnd(WidgetTester t) async {
  final list = find.byKey(const ValueKey('select-ride-list'));
  final position = t.widget<ListView>(list).controller!.position;
  position.jumpTo(position.maxScrollExtent);
  await v38Frames(t, 3);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
  });
  tearDown(v38UnpinClock);

  Future<void> open(
    WidgetTester t, {
    String language = 'en',
    double textScale = 1,
    Size size = const Size(402, 874),
  }) => pumpV38(
    t,
    ids: _ids,
    language: language,
    textScale: textScale,
    size: size,
    quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
  );

  testWidgets('under the last car: two lines of text, one thin line only over '
      'it, the small arrow, whole over the payment part', (t) async {
    await open(t);
    await v38JumpTo(t, 'full');
    await _toEnd(t);
    final row = t.getRect(find.byKey(_row));
    expect(row.top, greaterThan(v38ListTileRect(t, 'e').bottom - 0.5));
    // Owner 2026-12-23: "Don't leave space between top rated ... and the down
    // tab": it ends on the payment line.
    expect(row.bottom, closeTo(v38FrameLine(t), 1.5));
    expect(find.text('Top-rated drivers only').hitTestable(), findsOneWidget);
    expect(find.text('Checked, rated and trusted'), findsOneWidget);
    final line = t.getRect(find.byKey(const ValueKey('top-rated-row-line')));
    expect(line.left, 0);
    expect(line.right, 402);
    expect(line.height, 1, reason: 'one pixel at 1x');
    expect(line.top, closeTo(row.top, 0.01));
    final arrow = t.getRect(find.byKey(const ValueKey('top-rated-row-arrow')));
    expect(arrow.size, const Size(5, 9));
    // New rider design (owner 2027-01-02): the cars' frame is 5 pt wider at each side,
    // and the arrow keeps its distance to it (was 381.3).
    expect(arrow.right, closeTo(386.3, 1), reason: 'the picture\'s edge');
    final title = t.getRect(find.byKey(const ValueKey('top-rated-row-title')));
    final body = t.getRect(find.byKey(const ValueKey('top-rated-row-body')));
    expect(
      arrow.center.dy,
      closeTo((title.top + body.bottom) / 2, 0.6),
      reason: 'in the middle of the two texts',
    );
    await v38Close(t);
  });

  testWidgets('a tap anywhere on the row opens the page, "Got it" comes back '
      'to the same place', (t) async {
    await open(t);
    await v38JumpTo(t, 'full');
    await _toEnd(t);
    final before = t.getRect(find.byKey(_row));
    await t.tapAt(before.centerRight - const Offset(60, 0));
    await v38Frames(t, 30);
    expect(find.byType(TopRatedDriversPage), findsOneWidget);
    expect(find.text('Every driver is verified.'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('top-rated-got-it')));
    await v38Frames(t, 30);
    expect(find.byType(TopRatedDriversPage), findsNothing);
    expect(t.getRect(find.byKey(_row)), before);
    await v38Close(t);
  });

  testWidgets('it goes with the cars over it in the push and is not seen at '
      'the low stop', (t) async {
    await open(t);
    await v38JumpTo(t, 'full');
    await t.ensureVisible(
      find.byKey(const ValueKey('select-ride-tile-e')).first,
    );
    await v38Frames(t, 2);
    await t.tap(find.byKey(const ValueKey('select-ride-tile-e')).first);
    await v38Frames(t, 30);
    final g = await t.startGesture(
      t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))),
    );
    for (var i = 0; i < 90; i++) {
      await g.moveBy(const Offset(0, 5));
      await t.pump(const Duration(milliseconds: 16));
      expect(
        t.getRect(_all(_row)).top,
        greaterThan(v38ListTileRect(t, 'e').bottom - 1),
        reason: 'never over a car ($i)',
      );
    }
    await g.up();
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['e']);
    expect(
      t.getRect(_all(_row)).top,
      greaterThanOrEqualTo(t.getRect(find.byKey(kPay)).top - 1),
    );
    await v38Close(t);
  });

  for (final language in ['en', 'sv', 'fr']) {
    testWidgets('320 wide, text x2, $language: whole, nothing cut', (t) async {
      await open(
        t,
        language: language,
        textScale: 2,
        size: const Size(320, 568),
      );
      await v38JumpTo(t, 'full');
      await _toEnd(t);
      expect(t.takeException(), isNull);
      expect(
        t.getRect(find.byKey(_row)).bottom,
        lessThanOrEqualTo(t.getRect(find.byKey(kPay)).top),
      );
      await v38Close(t);
    });
  }
}
