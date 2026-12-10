// Owner 2026-12-10 (Select button mockups, test only, no app change): the
// real Choose a ride screen at MIDDLE (real fonts, 402 x 874 at 2x), with
// Movera and then Comfort chosen, and where the Select button sits. The
// three motion videos are composed from these captures by
// tool/button_mockups.py. Runs only when BTN_OUT is set.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../../ride_selection/r5/r5_harness.dart';
import '../../ride_selection/real_fonts.dart';
import '../../ride_selection/v38/v38_kit.dart';

void main() {
  final out = Platform.environment['BTN_OUT'];
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets('capture the Choose a ride screen for the button mockups', (
    tester,
  ) async {
    debugDisableShadows = false;
    v38PinClock();
    await pumpV38(
      tester,
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    await v38JumpTo(tester, 'middle');
    await precacheShownImages(tester);
    await v38Frames(tester, 10);
    final boundary =
        tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
    Future<void> shoot(String name) => tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    final book = find.byKey(const ValueKey('select-ride-book'));
    Rect r(Finder f) => tester.getRect(f);
    final rects = <String, Object>{};
    await shoot('movera');
    rects['book'] = [r(book).left, r(book).top, r(book).width, r(book).height];
    final comfort = v38Tile('comfort').first;
    rects['comfort'] = [r(comfort).center.dx, r(comfort).center.dy];
    final movera = v38Tile('economy').first;
    rects['movera'] = [r(movera).center.dx, r(movera).center.dy];
    await tester.tap(comfort);
    await v38Frames(tester, 10);
    await shoot('comfort');
    File('$out/rects.json').writeAsStringSync(jsonEncode(rects));
    await v38Close(tester);
    debugDisableShadows = true;
  }, skip: out == null);
}
