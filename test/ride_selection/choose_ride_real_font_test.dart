// TestFlight 92 (owner, real iPhone 402 pt): with the real fonts the
// names were cut ("Mo…"), every row read "◯ min", no badge showed and
// the top bar was missing. Ahem goldens hid all of it; these tests and
// goldens use Inter / Poppins / Urbanist (real_fonts.dart).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import 'r5/r5_harness.dart';
import 'real_fonts.dart';

/// The rides of TestFlight 92, then the longest real names.
const _ids = ['economy', 'comfort', 'xl', 'premium', 'electric'];
const _names = {
  'economy': 'Movera',
  'comfort': 'Comfort',
  'xl': 'Movera XL',
  'premium': 'Premium',
  'electric': 'Electric',
};
const _longIds = ['economy', 'priority', 'xl', 'premium', 'women'];
const _longNames = {
  'economy': 'Movera',
  'priority': 'Priority',
  'xl': 'Movera XL',
  'premium': 'Premium Electric',
  'women': 'Women for women',
};

/// The name as laid out is the whole name, at its own width (not cut by
/// an ellipsis, not squeezed by the price).
void _expectNameWhole(WidgetTester tester, String id, String name) {
  final title = find.byKey(ValueKey('select-ride-title-$id'));
  expect(title, findsOneWidget, reason: '$id has no name');
  final text = tester.widget<Text>(title);
  expect(text.data, name);
  expect(text.overflow, isNot(TextOverflow.ellipsis));
  final painted = tester.renderObject<RenderParagraph>(
    find.descendant(of: title, matching: find.byType(RichText)),
  );
  expect(
    painted.didExceedMaxLines,
    isFalse,
    reason: '$id: "$name" does not fit its line',
  );
  // The price never covers the name.
  final price = tester.getRect(find.byKey(ValueKey('select-ride-price-$id')));
  expect(
    tester.getRect(title).right,
    lessThanOrEqualTo(price.left + 0.5),
    reason: '$id: the price sits on the name',
  );
}

/// The screen's clock at 12:33:10 local time, so the goldens' arrival
/// times ("12:59 · 6 min") hold in every time zone and on every day.
void _pinClock() {
  final now = DateTime.now();
  var target = DateTime(now.year, now.month, now.day, 12, 33, 10);
  // Never a server clock ahead of the phone: before 12:33 local the quotes
  // (which expire 5 min after the phone's now) read as expired by the
  // server clock and the rows show no price; use yesterday's 12:33.
  if (target.isAfter(now)) target = target.subtract(const Duration(days: 1));
  ServerClock.observeDateHeader(
    HttpDate.format(target.toUtc()),
    receivedAt: now,
  );
  addTearDown(ServerClock.reset);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => debugDisableShadows = true);

  for (final (w, h, top) in const [
    (402.0, 874.0, 62.0),
    (375.0, 812.0, 50.0),
  ]) {
    final size = Size(w, h);
    final tag = '${w.toInt()}x${h.toInt()}';

    testWidgets('real font @ $tag: whole names, real times, badge', (
      tester,
    ) async {
      for (final (ids, names) in const [
        (_ids, _names),
        (_longIds, _longNames),
      ]) {
        await pumpV38(
          tester,
          size: size,
          top: top,
          ids: ids,
          names: names,
          quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
        );
        await v38JumpTo(tester, 'full');
        for (final id in ids) {
          if (find.byKey(ValueKey('select-ride-tile-$id')).evaluate().isEmpty) {
            continue;
          }
          _expectNameWhole(tester, id, names[id]!);
          // Line 2 is "HH:MM · 6 min", never a lone "min".
          expect(r5RowMinutes(tester, id), '6 min', reason: '$id time');
          expect(
            find.byKey(ValueKey('select-ride-arrival-$id')),
            findsOneWidget,
            reason: '$id has no arrival clock',
          );
        }
        // Movera, chosen first, carries the built-in RECOMMENDED badge on
        // its frame edge with no badge object from the server.
        expect(
          find.byKey(const ValueKey('select-ride-badge-economy')),
          findsOneWidget,
        );
        await v38Close(tester);
      }
    });

    testWidgets('real font @ $tag: chosen Priority shows FASTER', (
      tester,
    ) async {
      final selection = await pumpV38(
        tester,
        size: size,
        top: top,
        ids: _longIds,
        names: _longNames,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      await tester.tap(find.byKey(const ValueKey('select-ride-tile-priority')));
      await v38Frames(tester, 10);
      expect(selection.selectedRideId, 'priority');
      final badge = find.byKey(const ValueKey('select-ride-badge-priority'));
      expect(badge, findsWidgets);
      expect(
        find.descendant(of: badge.first, matching: find.text('FASTER')),
        findsOneWidget,
      );
      await v38Close(tester);
    });

    // Owner (TestFlight check after 92): "Select Premium" with no frame in
    // view at MIDDLE. The chosen ride is brought into view at every stop.
    testWidgets('real font @ $tag: the chosen ride is framed in view at '
        'MIDDLE', (tester) async {
      final selection = await pumpV38(
        tester,
        size: size,
        top: top,
        ids: _longIds,
        names: _longNames,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      // Up to FULL and back to MIDDLE by the handle, as a finger does.
      final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
      await tester.drag(handle, const Offset(0, -400));
      await v38Frames(tester, 15);
      final last = _longIds.last;
      await tester.tap(find.byKey(ValueKey('select-ride-tile-$last')));
      await v38Frames(tester, 10);
      expect(selection.selectedRideId, last);
      final full = v38SheetPixels(tester);
      await tester.drag(handle, Offset(0, full - size.height * 0.62));
      await v38Frames(tester, 20);
      final card = tester.getRect(
        find.byKey(ValueKey('select-ride-card-$last')),
      );
      final payTop = tester
          .getRect(find.byKey(const ValueKey('select-ride-payment')))
          .top;
      final sheetTop = tester
          .getRect(find.byKey(const ValueKey('select-ride-small-title')))
          .bottom;
      expect(card.top, greaterThanOrEqualTo(sheetTop - 0.5));
      expect(card.bottom, lessThanOrEqualTo(payTop + 0.5));
      await v38Close(tester);
    });

    // Owner 2026-12-10 (approved top-bar-grey-full-screen.png): no time =
    // the turning circle, then "min"; no "Finding time" / "Busy" word on the
    // row (was: the label, never "min").
    testWidgets('real font @ $tag: no time = the circle and "min", no word', (
      tester,
    ) async {
      await pumpV38(
        tester,
        size: size,
        top: top,
        ids: _ids,
        names: _names,
        quotes: R5Quotes(),
      );
      for (final id in _ids) {
        final row = find.byKey(ValueKey('select-ride-tile-$id'));
        if (row.evaluate().isEmpty) continue;
        final texts = find
            .descendant(of: row, matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data ?? '')
            .toList();
        expect(texts, contains('min'), reason: '$id: "min"');
        expect(texts, isNot(contains('Finding time')), reason: id);
        expect(texts, isNot(contains('Busy')), reason: id);
        final noTime = find.byKey(ValueKey('select-ride-no-time-$id'));
        final spinner = find.descendant(
          of: noTime,
          matching: find.byKey(ValueKey('select-ride-no-time-spinner-$id')),
        );
        expect(spinner, findsWidgets, reason: '$id: the circle');
        final min = find.descendant(of: noTime, matching: find.text('min'));
        expect(
          tester.getRect(spinner.first).right,
          lessThanOrEqualTo(tester.getRect(min.first).left),
          reason: '$id: the circle, then "min"',
        );
        // The circle and "min" fit in the row, nothing cut.
        expect(
          tester.getRect(min.first).right,
          lessThanOrEqualTo(tester.getRect(row.first).right),
        );
      }
      await v38Close(tester);
    });

    testWidgets('real font @ $tag: the top bar shows at open', (tester) async {
      await pumpV38(
        tester,
        size: size,
        top: top,
        ids: _ids,
        names: _names,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      final bar = find.byKey(const ValueKey('select-ride-top-bar-metro'));
      expect(bar, findsOneWidget);
      final sheetTop = tester
          .getTopLeft(find.byKey(const ValueKey('select-ride-sheet-handle')))
          .dy;
      expect(
        tester.getRect(bar).bottom,
        lessThan(sheetTop),
        reason: 'the sheet covers the top bar at open',
      );
      await v38Close(tester);
    });

    for (final language in const ['en', 'sv', 'fr']) {
      for (final scale in const [1.0, 1.3]) {
        if (scale != 1 && language != 'en') continue;
        final name =
            'real_font_${tag}_$language${scale == 1 ? '' : '_text1_3'}';
        testWidgets('golden $name (open, as the phone shows it)', (
          tester,
        ) async {
          debugDisableShadows = false;
          _pinClock();
          await pumpV38(
            tester,
            size: size,
            top: top,
            language: language,
            textScale: scale,
            ids: _longIds,
            names: _longNames,
            quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
          );
          await precacheShownImages(tester);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(v38Shot),
            matchesGoldenFile('goldens/choose_ride_$name.png'),
          );
          await v38Close(tester);
          debugDisableShadows = true;
        });
      }
    }
  }
}
