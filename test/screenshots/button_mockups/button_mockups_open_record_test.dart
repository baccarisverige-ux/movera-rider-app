// Owner 2026-12-10 (Select button opening mockups, test only, no app
// change): the real Choose a ride screen opening at MIDDLE (real fonts,
// 402 x 874 at 2x, 60 fps) with the current Unfold, then one ride change
// with the current name roll. tool/button_mockups_open.py builds the
// four-opening video from these frames. Runs only when BTN_REC is set.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ride_selection/r5/r5_harness.dart';
import '../../ride_selection/real_fonts.dart';
import '../../ride_selection/v38/v38_kit.dart';

void main() {
  final out = Platform.environment['BTN_REC'];
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets('record the opening and one ride change', (tester) async {
    debugDisableShadows = false;
    v38PinClock();
    // Decode the car pictures first, so the first frames show them.
    await tester.runAsync(() async {
      for (final name in ['economy', 'comfort']) {
        final stream = ExactAssetImage(
          'assets/images/rides/v38/car_$name.webp',
        ).resolve(ImageConfiguration.empty);
        final done = Completer<void>();
        stream.addListener(
          ImageStreamListener(
            (_, __) => done.complete(),
            onError: (_, __) => done.complete(),
          ),
        );
        await done.future;
      }
    });
    await pumpV38(
      tester,
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      settle: false,
    );
    var frame = 0;
    Future<void> shoot() async {
      final boundary =
          tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/f${(frame++).toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Map<String, Object>? rects;
    for (var i = 0; i < 216; i++) {
      await shoot();
      if (i == 70) {
        Rect r(Finder f) => tester.getRect(f);
        final book = r(find.byKey(const ValueKey('select-ride-book')));
        final pay = r(find.byKey(const ValueKey('select-ride-payment')).first);
        final comfort = r(v38Tile('comfort').first);
        rects = {
          'book': [book.left, book.top, book.width, book.height],
          'payTop': pay.top,
          'comfort': [comfort.center.dx, comfort.center.dy],
        };
      }
      if (i == 120) await tester.tap(v38Tile('comfort').first);
      await tester.pump(const Duration(microseconds: 16667));
    }
    File('$out/rects.json').writeAsStringSync(jsonEncode(rects));
    await v38Close(tester);
    debugDisableShadows = true;
  }, skip: out == null);
}
