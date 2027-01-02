// Plan job 10: with no promotion the Choose a ride screen is pixel for
// pixel what it was, but for the payment line with its light shadow (owner
// 2026-12-23, always there; it took the place of the old wide shadow).
// before/*.png were made with the code BEFORE the promotion row (rider main
// dcf55d6a). Made again on 2026-12-24 (twice), for the new colours of the
// whole page only (rider look, then clean and white; owner); never for
// anything else. Made again on 2027-01-02 for the new rider design. T13 (owner, APPROVED-ride-choice): the seat icons and the
// Personal chip's icon are left out (they are the filled royal blue person
// now), the pictures were not made again.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../choose_ride_v38_harness.dart';
import '../choose_ride_v38_step0_goldens_test.dart' show precacheShownImages;
import '../r5/r5_harness.dart';
import '../real_fonts.dart';

/// The pixel rows of the screen that differ from [file], without the places
/// [skip].
Future<List<int>> _differentRows(String file, List<Rect> skip) async {
  final codec = await ui.instantiateImageCodec(File(file).readAsBytesSync());
  final before = (await codec.getNextFrame()).image;
  final now =
      await (v38Shot.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
  expect((now.width, now.height), (before.width, before.height));
  final a = (await before.toByteData())!.buffer.asUint32List();
  final b = (await now.toByteData())!.buffer.asUint32List();
  final w = now.width;
  return [
    for (var y = 0; y < now.height; y++)
      if (Iterable<int>.generate(w).any(
        (x) =>
            a[y * w + x] != b[y * w + x] &&
            !skip.any((r) => r.contains(Offset(x + 0.5, y + 0.5))),
      ))
        y,
  ];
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
    debugDisableShadows = false;
  });
  tearDown(() {
    v38UnpinClock();
    debugDisableShadows = true;
  });

  for (final (name, size, top, bottom, scale, language) in const [
    ('402x874', Size(402, 874), 62.0, 34.0, 1.0, 'en'),
    ('320x568_text2_sv', Size(320, 568), 20.0, 0.0, 2.0, 'sv'),
  ]) {
    testWidgets('no promotion, $name: the same pixels as before', (t) async {
      await pumpV38(
        t,
        size: size,
        top: top,
        bottom: bottom,
        textScale: scale,
        language: language,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      // Not LOW any more: owner 2026-12-23 (decision 197), the whole sheet
      // stands 8 pt lower there, its frame on the line (pay_line_test.dart).
      for (final stop in ['middle', 'full']) {
        await v38JumpTo(t, stop);
        await precacheShownImages(t);
        // The line and its 5 pt shadow; above LOW also the old shadow, which
        // reached at most 48 pt over the footer's top.
        final line = t
            .getRect(find.byKey(const ValueKey('select-ride-pay-line')))
            .bottom
            .ceil();
        // Plan job 11: the map box goes up a little with the sheet. The text
        // the test shows in place of the map goes with it: left out at its
        // old place and at its new one.
        final map = t.getRect(find.byKey(const ValueKey('select-ride-map')));
        final standIn = t.getRect(
          find.textContaining('not yet supported by the maps plugin'),
        );
        // The chosen car's frame ends inside a pixel. The next row's white
        // used to lie over the rest of it and made it lighter (111, now the
        // frame's own 63); the push took that white away.
        final frame = v38ListTileRect(t, v38ChosenId(t)).bottom.floorToDouble();
        final skip = [
          Rect.fromLTRB(0, frame, size.width, frame + 1),
          Rect.fromLTRB(
            0,
            line - (stop == 'low' ? 6 : 48),
            size.width,
            line.toDouble(),
          ),
          standIn.inflate(1),
          standIn.shift(-map.topLeft).inflate(1),
          // T13: the filled royal blue person (seats and Personal chip).
          for (final e
              in find
                  .byWidgetPredicate(
                    (w) =>
                        w.key is ValueKey<String> &&
                        ((w.key! as ValueKey<String>).value.startsWith(
                              'select-ride-meta-person-',
                            ) ||
                            (w.key! as ValueKey<String>).value ==
                                'ride-profile-chip-personal'),
                  )
                  .evaluate())
            // The seat is drawn a little lower than its box (its foot).
            t.getRect(find.byWidget(e.widget)).inflate(4),
        ];
        final different = await t.runAsync(
          () => _differentRows(
            'test/ride_selection/promo_row/before/no_promo_${name}_$stop.png',
            skip,
          ),
        );
        expect(different, isEmpty, reason: '$stop: rows that differ');
      }
      debugDisableShadows = true;
      await v38Close(t);
    });
  }
}
