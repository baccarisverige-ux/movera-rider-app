// Plan job 10: with no promotion the Choose a ride screen is pixel for
// pixel what it was, but for the payment line with its light shadow (owner
// 2026-12-23, always there; it took the place of the old wide shadow).
// before/*.png were made with the code BEFORE the promotion row (rider main
// dcf55d6a); never make them again.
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

/// The pixel rows of the screen that differ from [file], without the rows
/// [skip] (first, past the last).
Future<List<int>> _differentRows(String file, (int, int) skip) async {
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
      if (y < skip.$1 || y >= skip.$2)
        if (Iterable<int>.generate(w).any((x) => a[y * w + x] != b[y * w + x]))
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
      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(t, stop);
        await precacheShownImages(t);
        // The line and its 5 pt shadow; above LOW also the old shadow, which
        // reached at most 48 pt over the footer's top.
        final line = t
            .getRect(find.byKey(const ValueKey('select-ride-pay-line')))
            .bottom
            .ceil();
        final skip = (line - (stop == 'low' ? 6 : 48), line);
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
