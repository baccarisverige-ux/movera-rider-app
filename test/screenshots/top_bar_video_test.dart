// Owner (after TestFlight 92): the top bar's metro switch, recorded at 60
// fps (real fonts) from the real Choose a ride screen. Frames are written
// only with RECORD_TOP_BAR=<dir>; the test itself checks the timing: the
// pickup face holds ~4.5 s, then a 600 ms slide brings the drop-off face.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('top bar metro: 4.5 s hold, 600 ms slide, recorded', (
    tester,
  ) async {
    final before = SlotMotion.enabled;
    SlotMotion.enabled = true;
    addTearDown(() => SlotMotion.enabled = before);
    await pumpV38(
      tester,
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      settle: false,
    );
    // The page's first frames (the bar is built a little after mount).
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    final out = Platform.environment['RECORD_TOP_BAR'];
    final face0 = find.byKey(const ValueKey('top-bar-metro-face-0'));
    final face1 = find.byKey(const ValueKey('top-bar-metro-face-1'));
    double top(Finder f) => tester.getTopLeft(f).dy;
    final rest = top(face0);
    // Hold: 4 s on, the pickup face has not moved.
    await tester.pump(const Duration(milliseconds: 3700));
    expect(top(face0), closeTo(rest, 0.5));
    var frame = 0;
    Future<void> shoot() async {
      if (out == null) return;
      final boundary =
          tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final crop = await _crop(image, const Rect.fromLTWH(0, 50, 402, 90));
        final bytes = await crop.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/f${(frame++).toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    // 1.5 s at 60 fps around the switch (4.3 s .. 5.8 s).
    for (var i = 0; i < 90; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    // After the 600 ms slide the drop-off face sits where the pickup was.
    expect(top(face1), closeTo(rest, 0.5));
    await v38Close(tester);
  });

  testWidgets('pay row: Personal -> Business switch, recorded', (tester) async {
    await pumpV38(
      tester,
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    final out = Platform.environment['RECORD_PAY_SWITCH'];
    var frame = 0;
    Future<void> shoot() async {
      if (out == null) return;
      final boundary =
          tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final crop = await _crop(image, const Rect.fromLTWH(0, 700, 402, 74));
        final bytes = await crop.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/p${(frame++).toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    for (var i = 0; i < 20; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    await tester.tap(find.byKey(const ValueKey('ride-profile-business')));
    for (var i = 0; i < 40; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    await tester.tap(find.byKey(const ValueKey('ride-profile-personal')));
    for (var i = 0; i < 40; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.text('Personal'), findsOneWidget);
    await v38Close(tester);
  });
}

Future<ui.Image> _crop(ui.Image image, Rect pt) async {
  const s = 2.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(pt.left * s, pt.top * s, pt.width * s, pt.height * s),
    Rect.fromLTWH(0, 0, pt.width * s, pt.height * s),
    Paint(),
  );
  return recorder.endRecording().toImage(
    (pt.width * s).round(),
    (pt.height * s).round(),
  );
}
