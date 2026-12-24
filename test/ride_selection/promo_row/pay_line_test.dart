// Owner 2026-12-23 ("don't forget the line ... very light gray line above
// the pay in car tab"; job-22-approved-white-line.png): one physical pixel,
// #DEDEE0, full width, over the payment part, at EVERY place of the sheet.
// Read from the drawn picture, not from the widgets: the old line was in the
// tree and never seen (the white strip was painted over it).
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import '../choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import '../r5/r5_harness.dart';
import '../real_fonts.dart';

const _icon = ValueKey('select-ride-pay-logo');

/// The drawn screen: the rows (in physical pixels) that are the line's
/// colour from the left edge to the right one, and how dark the row over the
/// first of them is.
///
/// [card]: the chosen car's card; how far the worst pixel of the middle
/// of its lower blue edge is off the blue (0: whole and blue).
Future<({List<int> rows, int over, int frame})> _lines(
  WidgetTester t,
  String shot,
  Rect Function() card,
) async {
  await precacheShownImages(t);
  // Read now: a row may glide while the pictures load.
  final frame = card();
  final px = t.view.devicePixelRatio;
  return (await t.runAsync(() async {
    final image =
        await (v38Shot.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage(pixelRatio: px);
    final dir = Platform.environment['PROMO_SHOTS'];
    if (dir != null) {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$shot.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    final w = image.width;
    bool isLine(int y) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        if (bytes[i] != 0xDE || bytes[i + 1] != 0xDE || bytes[i + 2] != 0xE0) {
          return false;
        }
      }
      return true;
    }

    final rows = [
      for (var y = 0; y < image.height; y++)
        if (isLine(y)) y,
    ];
    // The frame is 2 pt: the row in its middle, without the round corners.
    final edge = ((frame.bottom - 1) * px).floor();
    var lightest = 0;
    for (
      var x = ((frame.left + 24) * px).round();
      x < (frame.right - 24) * px;
      x++
    ) {
      // Rider look (owner 2026-12-24): the frame is #5AB2FF, it was black.
      final v = (bytes[(edge * w + x) * 4] - 0x5A).abs();
      if (v > lightest) lightest = v;
    }
    return (
      rows: rows,
      over: rows.isEmpty ? 0 : _at(bytes, w, rows.first - 1),
      frame: lightest,
    );
  }))!;
}

/// The blue part of the colour: the sheet's sky (rider look, 2026-12-24) is
/// white there but for 3 of 255, so only the shadow makes it darker.
int _at(Uint8List bytes, int w, int y) => bytes[(y * w + 4) * 4 + 2];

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

  for (final promo in [false, true]) {
    for (final last in [false, true]) {
      final name =
          '${promo ? 'promotion' : 'no promotion'}, '
          '${last ? 'last' : 'first'} car chosen';
      testWidgets('$name: the line is seen at every place of the sheet', (
        t,
      ) async {
        await pumpV38(
          t,
          ids: const ['a', 'b', 'c'],
          promotion: promo,
          quotes: promo
              ? V38DemoQuotes(discountMinor: 2590)
              : R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
        );
        t.view
          ..devicePixelRatio = 3
          ..physicalSize = const Size(1206, 2622)
          ..padding = const FakeViewPadding(top: 186, bottom: 102)
          ..viewPadding = const FakeViewPadding(top: 186, bottom: 102);
        await v38Frames(t, 5);
        final chosen = last ? 'c' : 'a';
        await v38JumpTo(t, 'full');
        if (last) {
          await t.tap(find.byKey(const ValueKey('select-ride-tile-c')));
          await v38Frames(t, 10);
        }
        final shot = 'pay-line-${promo ? 'promo' : 'plain'}-$chosen';

        Future<void> check(String where) async {
          final seen = await _lines(
            t,
            '$shot-${where.replaceAll(' ', '-')}',
            () => v38ListTileRect(t, chosen),
          );
          final card = v38ListTileRect(t, chosen);
          expect(seen.rows, hasLength(1), reason: '$where: one pixel, drawn');
          expect(
            seen.over,
            inInclusiveRange(0xF4, 0xFE),
            reason: '$where: a very light shadow over it',
          );
          final line = seen.rows.single / 3;
          expect(
            line,
            lessThanOrEqualTo(t.getRect(find.byKey(_icon)).top - 6),
            reason: '$where: over the payment part',
          );
          // The chosen car over the line: its blue frame is whole, nothing
          // white lies over it (at the low stop always).
          if (where == 'low' || card.bottom < line - 1) {
            expect(seen.frame, lessThan(12), reason: '$where: frame whole');
          }
          if (where == 'low') {
            // Owner 2026-12-23 (decision 197, frame-line.png): the frame
            // stands ON the line, for every car.
            expect(
              line - v38ListTileRect(t, chosen).bottom,
              closeTo(0, 0.4),
              reason: 'low: the frame is on the line',
            );
          }
        }

        for (final stop in ['full', 'middle', 'low']) {
          await v38JumpTo(t, stop);
          // The frame's own height settles in 340 ms.
          await v38Frames(t, 25);
          await check(stop);
        }
        // Under the finger, all the way up.
        final finger = await t.startGesture(
          t.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))),
        );
        await finger.moveBy(const Offset(0, -20));
        await t.pump();
        for (var i = 0; i < 6; i++) {
          await finger.moveBy(const Offset(0, -45));
          await t.pump();
          await check('dragging $i');
        }
        await finger.up();
        await v38Frames(t, 40);
        await v38Close(t);
      });
    }
  }
}
