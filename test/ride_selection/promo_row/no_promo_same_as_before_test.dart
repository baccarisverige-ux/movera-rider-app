// Plan job 10: with no promotion the Choose a ride screen is pixel for
// pixel what it was, but for the footer's new top edge (owner 2026-12-22,
// approved with job 10), the new calendar in its grey button (job
// 12) and the last 1 pt of the chosen ride's description (B14: its letters
// were cut there). Plan job 11: the map box goes up a little with the sheet
// near full, so the stand-in text the test shows in place of the map is left
// out, at its old place and its new one. before/*.png were made with the code
// BEFORE the promotion row (commit c2be713); never make them again.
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

/// The pixels of the screen that differ from [file], outside [skip].
Future<List<Offset>> _different(String file, List<Rect> skip) async {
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
    for (var i = 0; i < a.length; i++)
      if (a[i] != b[i])
        if (Offset(i % w + 0.5, i ~/ w + 0.5) case final p
            when !skip.any((r) => r.contains(p)))
          p,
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
        // At LOW the footer has no edge. Above it the old shadow reached at
        // most 48 pt over the footer's top.
        final edge = t.getRect(find.byKey(kFooterTop)).top.floorToDouble();
        final note = find.byKey(const ValueKey('select-ride-note-economy'));
        final map = t.getRect(find.byKey(const ValueKey('select-ride-map')));
        final standIn = t.getRect(
          find.textContaining('not yet supported by the maps plugin'),
        );
        final skip = <Rect>[
          standIn.inflate(1),
          standIn.shift(-map.topLeft).inflate(1),
          if (stop != 'low') Rect.fromLTRB(0, edge - 48, size.width, edge + 2),
          t
              .getRect(
                find.byKey(const ValueKey('select-ride-book-later-icon')),
              )
              .inflate(1),
          for (final e in note.evaluate())
            if (t.getRect(find.byElementPredicate((x) => x == e)) case final r)
              Rect.fromLTRB(r.left, r.bottom - 1, r.right, r.bottom + 2),
        ];
        final different = await t.runAsync(
          () => _different(
            'test/ride_selection/promo_row/before/no_promo_${name}_$stop.png',
            skip,
          ),
        );
        expect(different, isEmpty, reason: '$stop: pixels that differ');
      }
      debugDisableShadows = true;
      await v38Close(t);
    });
  }
}
