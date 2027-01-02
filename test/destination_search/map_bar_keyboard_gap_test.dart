// CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08): keyboard up, no Choose
// on map bar and no grey layer (the page and what is painted behind the
// keyboard are white, opaque); keyboard down, the white bar sits at the
// bottom above the safe area. (Replaces the 2026-12-06 grey-gap rules.)
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import '../rider_look/find_drawing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> pump(
    WidgetTester t, {
    double keyboard = 0,
    double safe = 0,
    String destination = '',
    String? finishLabel,
  }) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    t.view.padding = FakeViewPadding(bottom: safe * 3);
    t.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Sergels torg 1',
          destinationAddress: destination,
          finishLabel: finishLabel,
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Color scaffoldBg(WidgetTester t) => t
      .widget<Scaffold>(
        find.descendant(
          of: find.byType(RoutePickerPage),
          matching: find.byType(Scaffold),
        ),
      )
      .backgroundColor!;

  final bar = find.byKey(const ValueKey('route-picker-map-bar'));

  testWidgets('keyboard open: no bar, white behind the keyboard', (t) async {
    await pump(t, keyboard: 300);
    expect(bar, findsNothing);
    expect(scaffoldBg(t), Colors.white);
    expect(scaffoldBg(t).a, 1.0);
    final body = t.widget<ColoredBox>(
      find.byKey(const ValueKey('route-picker-body-white')),
    );
    expect(body.color, Colors.white);
  });

  testWidgets('keyboard closed: page background white', (t) async {
    await pump(t);
    expect(scaffoldBg(t), Colors.white);
  });

  testWidgets('keyboard closed: bar at the bottom, white through safe area', (
    t,
  ) async {
    await pump(t, safe: 34);
    final r = t.getRect(bar);
    expect(r.bottom, 844);
    expect(r.height, 52 + 34);
    expect(r.width, 390);
    final c = t.widget<Container>(
      find.descendant(of: bar, matching: find.byType(Container)).first,
    );
    expect((c.decoration! as BoxDecoration).color, Colors.white);
    final pin = t.getRect(
      find.descendant(of: bar, matching: findDrawing(AppAssets.pinBlack)),
    );
    // Pin and label above the safe area, centred in the 52 pt.
    expect(pin.bottom, lessThanOrEqualTo(844 - 34));
    // The black pin stands 5 pixels above the middle, as in 05-search.png.
    expect(pin.center.dy, closeTo(r.top + 26 - 5 / 3, .5));
  });

  // Owner 2026-12-09 (old: 'bar gone in every keyboard frame, back when it
  // is down'): no bar while the keyboard opens or stays open; from the first
  // closing frame the bar rides on the keyboard edge and lands at 0.
  testWidgets('no bar while opening, rides up with the closing keyboard', (
    t,
  ) async {
    await pump(t, safe: 34);
    for (final inset in <double>[0, 2, 50, 150, 300, 300]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(
        bar,
        inset == 0 ? findsOneWidget : findsNothing,
        reason: 'opening $inset',
      );
      expect(scaffoldBg(t), Colors.white, reason: 'opening $inset');
    }
    for (final inset in <double>[298, 150, 50, 20, 2, 0]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(bar, findsOneWidget, reason: 'closing $inset');
      final r = t.getRect(bar);
      expect(r.bottom, 844 - inset, reason: 'closing $inset');
      expect(r.height, 52 + math.max(0, 34 - inset), reason: 'closing $inset');
      expect(scaffoldBg(t), Colors.white, reason: 'closing $inset');
    }
  });

  testWidgets('keyboard re-opening mid-close hides the bar again', (t) async {
    await pump(t, keyboard: 300, safe: 34);
    t.view.viewInsets = FakeViewPadding(bottom: 200 * 3);
    await t.pump();
    expect(bar, findsOneWidget);
    t.view.viewInsets = FakeViewPadding(bottom: 250 * 3);
    await t.pump();
    expect(bar, findsNothing);
  });

  testWidgets('list content scrolls above the bar, never under it', (t) async {
    for (final k in <double>[0, 300]) {
      await pump(t, keyboard: k, safe: 34);
      final list = find.descendant(
        of: find.byType(RoutePickerPage),
        matching: find.byType(ListView),
      );
      await t.drag(list.first, const Offset(0, -5000));
      await t.pumpAndSettle();
      final s = t.state<ScrollableState>(
        find.descendant(of: list.first, matching: find.byType(Scrollable)),
      );
      final last = t.widget<ListView>(list.first).padding as EdgeInsets;
      if (k == 0) {
        expect(last.bottom, greaterThanOrEqualTo(844 - t.getRect(bar).top));
      } else {
        // Keyboard up: no bar, so no room kept for it (no gap).
        expect(last.bottom, 24, reason: 'keyboard $k');
      }
      expect(s.position.pixels, s.position.maxScrollExtent);
    }
  });

  // Rewritten (old: 'shorter bar, pin and text low near the keyboard edge').
  testWidgets('keyboard up: no bar, no 40 pt shape, not in Semantics', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await pump(t, safe: 34);
    for (final inset in <double>[2, 50, 150, 300]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(bar, findsNothing, reason: 'inset $inset');
      expect(find.text('Choose on map'), findsNothing, reason: 'inset $inset');
      expect(
        find.bySemanticsLabel('Choose on map'),
        findsNothing,
        reason: 'inset $inset',
      );
    }
    handle.dispose();
  });

  // Rewritten (old: 'size changes smoothly with the inset, no jump').
  testWidgets('no jump: bar, list padding and Done move in one frame', (
    t,
  ) async {
    await pump(t, safe: 34, destination: 'Odengatan 1', finishLabel: 'Done');
    final done = find.byKey(const ValueKey('route-picker-done'));
    EdgeInsets pad() =>
        t
                .widget<ListView>(
                  find
                      .descendant(
                        of: find.byType(RoutePickerPage),
                        matching: find.byType(ListView),
                      )
                      .first,
                )
                .padding!
            as EdgeInsets;
    for (var k = 0.0; k <= 300; k += 2) {
      t.view.viewInsets = FakeViewPadding(bottom: k * 3);
      await t.pump();
      final h = bar.evaluate().isEmpty ? 0.0 : t.getRect(bar).height;
      expect(h == 0 || h == 52 + 34, isTrue, reason: 'inset $k h $h');
      expect(h == 0, k > 0, reason: 'inset $k');
      // Same frame: list keeps exactly the bar's room, Done sits 16 above.
      expect(pad().bottom, 24 + h, reason: 'inset $k');
      expect(t.getRect(done).bottom, 844 - k - h - 16, reason: 'inset $k');
    }
    // Owner 2026-12-09 (old: closing h 0 until inset 0): closing, the bar
    // is there from the first frame, its white through the safe area
    // growing only as the keyboard uncovers it (no step), and the list and
    // Done follow it in the same frame.
    var last = 0.0;
    for (var k = 298.0; k >= 0; k -= 2) {
      t.view.viewInsets = FakeViewPadding(bottom: k * 3);
      await t.pump();
      final h = t.getRect(bar).height;
      expect(h, 52 + math.max(0, 34 - k), reason: 'inset $k');
      if (k < 298) {
        expect(h - last, lessThanOrEqualTo(2.01), reason: 'inset $k');
      }
      last = h;
      expect(pad().bottom, 24 + h, reason: 'inset $k');
      expect(t.getRect(done).bottom, 844 - k - h - 16, reason: 'inset $k');
    }
  });

  testWidgets('bar appearing does not move the scroll offset', (t) async {
    await pump(t, keyboard: 300, safe: 34);
    final s = t.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(RoutePickerPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final before = s.position.pixels;
    // Owner 2026-12-09: also while it rides up with the closing keyboard.
    for (final k in <double>[250, 150, 20, 0]) {
      t.view.viewInsets = FakeViewPadding(bottom: k * 3);
      await t.pump();
      expect(bar, findsOneWidget, reason: 'inset $k');
      expect(s.position.pixels, before, reason: 'inset $k');
    }
  });

  // Fable: hardware keyboard / web: inset stays 0 while focused.
  testWidgets('no-inset keyboard: bar shows while typing, under the list', (
    t,
  ) async {
    await pump(t, safe: 34);
    await t.enterText(
      find.byKey(const ValueKey('route-picker-field-destination')),
      'Oden',
    );
    await t.pump(const Duration(seconds: 1));
    expect(bar, findsOneWidget);
    expect(t.getRect(bar).bottom, 844);
    final list = find
        .descendant(
          of: find.byType(RoutePickerPage),
          matching: find.byType(ListView),
        )
        .first;
    final pad = t.widget<ListView>(list).padding! as EdgeInsets;
    expect(pad.bottom, greaterThanOrEqualTo(844 - t.getRect(bar).top));
    expect(t.getRect(list).bottom, lessThanOrEqualTo(844));
  });
}
