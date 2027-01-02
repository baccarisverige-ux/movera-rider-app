// New rider design (owner 2027-01-02), 08b-category-full.png: a soft shadow of 17 pt
// over the white payment part, at EVERY place of the sheet (it took the place
// of the thin grey line of 2026-12-23). Read from the drawn picture, not from
// the widgets.
import 'dart:io';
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

/// The drawn screen at its left edge, beside the cards: how light it is just
/// over the payment part ([near]), at the shadow's half ([half]) and over the
/// shadow ([far]), and in the payment part ([under]).
///
/// [card]: the chosen car's card; how far the worst pixel of the middle
/// of its lower black edge is off the black (0: whole and black).
Future<({int near, int half, int far, int under, int frame})> _shade(
  WidgetTester t,
  String shot,
  Rect Function() card,
) async {
  await precacheShownImages(t);
  // Read now: a row may glide while the pictures load.
  final frame = card();
  final line = t
      .getRect(find.byKey(const ValueKey('select-ride-pay-line')))
      .bottom;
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
    int at(double y) => bytes[((y * px).floor() * w + 12) * 4];
    // The frame is 3 pt: the row in its middle, without the round corners.
    final edge = ((frame.bottom - 1.5) * px).floor();
    var lightest = 0;
    for (
      var x = ((frame.left + 24) * px).round();
      x < (frame.right - 24) * px;
      x++
    ) {
      final v = bytes[(edge * w + x) * 4];
      if (v > lightest) lightest = v;
    }
    return (
      near: at(line - 0.6),
      half: at(line - 8),
      far: at(line - 18),
      under: at(line + 1),
      frame: lightest,
    );
  }))!;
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

  for (final promo in [false, true]) {
    for (final last in [false, true]) {
      final name =
          '${promo ? 'promotion' : 'no promotion'}, '
          '${last ? 'last' : 'first'} car chosen';
      testWidgets('$name: the shadow is seen at every place of the sheet', (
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
          final seen = await _shade(
            t,
            '$shot-${where.replaceAll(' ', '-')}',
            () => v38ListTileRect(t, chosen),
          );
          final card = v38ListTileRect(t, chosen);
          final line = v38FrameLine(t);
          expect(seen.under, 255, reason: '$where: the payment part is white');
          expect(
            seen.near,
            inInclusiveRange(232, 242),
            reason: '$where: a light shadow over it',
          );
          expect(
            seen.half,
            inInclusiveRange(seen.near + 4, 253),
            reason: '$where: softer higher up',
          );
          expect(seen.far, 255, reason: '$where: gone over 17 pt');
          expect(
            line,
            lessThanOrEqualTo(t.getRect(find.byKey(_icon)).top - 6),
            reason: '$where: over the payment part',
          );
          // The chosen car over the line: its black frame is whole, nothing
          // white lies over it (at the low stop always).
          if (where == 'low' || card.bottom < line - 18) {
            expect(seen.frame, lessThan(24), reason: '$where: frame whole');
          }
          if (where == 'low') {
            expect(
              line - v38ListTileRect(t, chosen).bottom,
              closeTo(0, 0.4),
              reason: 'low: the frame is on the footer\'s top',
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
