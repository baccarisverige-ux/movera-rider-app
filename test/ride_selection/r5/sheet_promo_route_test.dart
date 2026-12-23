// CHOOSE-RIDE-REDESIGN R-5 (3, 4): the sheet's list on open / close and on
// a switch, reduce motion, the promo band and this screen's route colour.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/styles/route_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import 'r5_harness.dart';

const _many = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j'];

ScrollPosition _list(WidgetTester tester) => tester
    .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
    .controller!
    .position;

double _footerTop(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('select-ride-footer-drag'))).top;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('closing pins the chosen ride on the pay line; opening shows '
      'the list from its top', (tester) async {
    await pumpV38(tester, ids: _many, quotes: R5Quotes(fallbackEta: 5));
    await v38JumpTo(tester, 'full');
    _list(tester).jumpTo(120);
    await v38Frames(tester, 2);
    expect(_list(tester).pixels, 120);
    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    // Full -> middle by the handle: the chosen ride, scrolled above the view,
    // comes back to the view's top.
    await tester.tap(handle);
    await v38Frames(tester, 20);
    final listTop = tester
        .getRect(find.byKey(const ValueKey('select-ride-list-stack')))
        .top;
    expect(
      v38ListTileRect(tester, v38ChosenId(tester)).top,
      greaterThanOrEqualTo(listTop - 0.5),
    );
    // Close by the handle area: the chosen ride sits on the pay line, and
    // the list is at its top (only the chosen row shows at LOW).
    await tester.fling(handle, const Offset(0, 300), 1500);
    await v38Frames(tester, 20);
    final low = v38LowFit(tester);
    // Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line):
    // the frame sits right on the pay row, the footer's top strip clear
    // (was: up to 20 pt above the footer's top).
    // Owner 2026-12-23 (decision 197): on the payment line.
    expect(low.cardBottom, closeTo(v38FrameLine(tester), 0.5));
    expect(_list(tester).pixels, 0);
    expect(v38FooterTopAlpha(tester), 0);
    expect(
      find.byKey(const ValueKey('select-ride-book')).hitTestable(),
      findsOneWidget,
    );
    // Open again: the list starts at its top.
    await tester.tap(handle);
    await v38Frames(tester, 20);
    expect(_list(tester).pixels, 0);
    await v38Close(tester);
  });

  for (final reader in [false, true]) {
    testWidgets('a tap on a ride half under the pay line: it stays where it is '
        '(owner, decision 199); with a screen reader ($reader) it comes into '
        'view', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: reader);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final selection = await pumpV38(
        tester,
        ids: _many,
        quotes: R5Quotes(fallbackEta: 5),
      );
      await v38JumpTo(tester, 'full');
      // CHOOSE-RIDE-REDESIGN R-3b: R-4's taller rows (96 pt) leave the
      // first cut row only 8 pt above the pay line; scroll 40 pt so one
      // clearly straddles it (deliberate fixture update).
      _list(tester).jumpTo(40);
      await v38Frames(tester, 2);
      final footerTop = _footerTop(tester);
      // The first ride whose top shows above the pay line but whose bottom
      // is under it.
      String? half;
      for (final id in _many) {
        final f = find.byKey(ValueKey('select-ride-tile-$id'));
        if (f.evaluate().isEmpty) continue;
        final r = tester.getRect(f);
        if (r.top < footerTop - 12 && r.bottom > footerTop + 1) {
          half = id;
          break;
        }
      }
      expect(half, isNotNull, reason: 'no ride under the pay line');
      final top = tester.getRect(
        find.byKey(ValueKey('select-ride-tile-$half')),
      );
      await tester.tapAt(Offset(top.center.dx, top.top + 6));
      await v38Frames(tester, 10);
      expect(selection.selectedRideId, half);
      final after = tester.getRect(
        find.byKey(ValueKey('select-ride-tile-$half')),
      );
      if (reader) {
        expect(after.bottom, lessThanOrEqualTo(_footerTop(tester) + 0.5));
      } else {
        // (Its frame has 3 pt less padding than a row without one.)
        expect(after.top, closeTo(top.top, 4));
      }
      await v38Close(tester);
    });
  }

  testWidgets('reduce motion: the sheet is at its stop at once', (
    tester,
  ) async {
    await pumpV38(tester, reduceMotion: true);
    final sheet = v38Sheet(tester);
    await tester.tap(find.byKey(const ValueKey('select-ride-sheet-handle')));
    await tester.pump();
    expect(sheet.controller!.size, closeTo(sheet.maxChildSize, 0.0001));
    await v38Close(tester);
  });

  // The promo band (black, R-5) was replaced by the promotion row (owner
  // 2026-12-22): test/ride_selection/promo_row/promo_row_test.dart.

  test('route end colour chooseRideEnd on Choose your ride only', () {
    expect(RiderRouteStyle.chooseRideAt(0), RiderRouteStyle.pickup);
    expect(RiderRouteStyle.chooseRideAt(1), RiderRouteStyle.chooseRideEnd);
    expect(RiderRouteStyle.chooseRideEnd, isNot(RiderRouteStyle.destination));
    // Every other map keeps its line.
    expect(RiderRouteStyle.at(1), RiderRouteStyle.destination);
  });
}
