// Owner (after TestFlight 92): the top bar's metro switch, recorded at 60
// fps (real fonts) from the real Choose a ride screen. Frames are written
// only with RECORD_TOP_BAR=<dir>; the test itself checks the timing: the
// pickup face holds 6 s, then a 900 ms soft change brings the drop-off face.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';
import '../ride_selection/v38/v38_kit.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('top bar metro: 6 s hold, 900 ms soft change, recorded', (
    tester,
  ) async {
    final before = SlotMotion.enabled;
    SlotMotion.enabled = true;
    addTearDown(() => SlotMotion.enabled = before);
    await pumpV38(
      tester,
      // The phone's look: full addresses and the "+" (Fable fix 6).
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      onAddStop: () {},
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
    // Hold: ~5.9 s on, the pickup face has not moved (6 s per face).
    await tester.pump(const Duration(milliseconds: 5600));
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
    // After the 900 ms change the drop-off face sits where the pickup was.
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

  testWidgets('close glide: 5th ride -> LOW -> MIDDLE, recorded', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      onAddStop: () {},
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    final out = Platform.environment['RECORD_CLOSE_GLIDE'];
    var frame = 0;
    Future<void> shoot() async {
      if (out == null) return;
      final boundary =
          tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/g${(frame++).toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await shoot();
        await tester.pump(const Duration(microseconds: 16667));
      }
    }

    // A finger drag on the handle over [steps] frames, then the snap.
    Future<void> slide(double dy, int steps) async {
      final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
      final g = await tester.startGesture(tester.getCenter(handle));
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(0, dy / steps));
        await shoot();
        await tester.pump(const Duration(microseconds: 16667));
      }
      await g.up();
      await frames(36);
    }

    await slide(-420, 18);
    final ids = v38CardIds(tester);
    final fifth = ids[4];
    await tester.tap(find.byKey(ValueKey('select-ride-tile-$fifth')));
    // Choosing a ride asks the server for its price again: the recording
    // waits for that answer (no price roll while the sheet moves).
    for (var i = 0; i < 120 && selection.isQuoting(fifth); i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(microseconds: 16667));
    }
    await frames(30);
    expect(selection.selectedRideId, fifth);
    expect(selection.isQuoting(fifth), isFalse);
    // Down to LOW: the chosen row glides onto the pay line.
    await slide(640, 24);
    final low = find.byKey(const ValueKey('select-ride-low-row-drag'));
    expect(
      find.descendant(
        of: low,
        matching: find.byKey(ValueKey('select-ride-tile-$fifth')),
      ),
      findsOneWidget,
    );
    await frames(20);
    // Up to MIDDLE: the chosen row stays framed in view.
    await slide(-200, 18);
    final card = visibleCard(tester, fifth);
    final pay = tester.getRect(
      find.byKey(const ValueKey('select-ride-payment')),
    );
    expect(card.bottom, lessThanOrEqualTo(pay.top + 0.5));
    await frames(20);
    await v38Close(tester);
  });

  // Owner: while the finger drags the sheet (any distance, every frame),
  // the chosen ride is never hidden: it sticks just above the pay row.
  for (final drag in const [10.0, 50.0, 150.0]) {
    testWidgets('chosen row keeps its place: 5th ride, drag down '
        '${drag.toInt()} pt slowly, fully visible in every frame', (
      tester,
    ) async {
      final selection = await pumpV38(
        tester,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
      await tester.drag(handle, const Offset(0, -420));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 17));
      }
      final fifth = v38CardIds(tester)[4];
      await tester.tap(find.byKey(ValueKey('select-ride-tile-$fifth')));
      for (var i = 0; i < 120 && selection.isQuoting(fifth); i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 17));
      }
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 17));
      }
      expect(selection.selectedRideId, fifth);
      // Owner: the rows keep their place on screen while the sheet moves
      // (the list scrolls with it); a small drag does not move the chosen
      // row at all.
      final restTop = visibleCard(tester, fifth).top;
      final out = Platform.environment['RECORD_STICKY'];
      var frame = 0;
      void check(String when) {
        final card = visibleCard(tester, fifth);
        final pay = tester
            .getRect(find.byKey(const ValueKey('select-ride-payment')))
            .top;
        final title = tester
            .getRect(find.byKey(const ValueKey('select-ride-small-title')))
            .bottom;
        expect(card.bottom, lessThanOrEqualTo(pay + 8.5), reason: when);
        expect(card.top, greaterThanOrEqualTo(title - 0.5), reason: when);
        if (drag == 10 && !when.startsWith('settle')) {
          expect(card.top, closeTo(restTop, 1), reason: '$when: stays put');
        }
      }

      Future<void> shoot() async {
        if (out == null || drag != 150) return;
        final boundary =
            tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$out/s${(frame++).toString().padLeft(4, '0')}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      final g = await tester.startGesture(tester.getCenter(handle));
      final steps = (drag / 2).ceil();
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(0, drag / steps));
        await tester.pump(const Duration(microseconds: 16667));
        check('down ${i + 1}/$steps');
        await shoot();
      }
      // Slowly back up while the finger stays down.
      for (var i = 0; i < steps; i++) {
        await g.moveBy(Offset(0, -drag / steps));
        await tester.pump(const Duration(microseconds: 16667));
        check('up ${i + 1}/$steps');
        await shoot();
      }
      await g.up();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        check('settle $i');
        await shoot();
      }
      await v38Close(tester);
    });
  }

  // Owner: the sheet behaves as before; only the chosen row moves: it
  // slides up over the rows above it when it would be hidden and back to
  // its own place when the sheet opens. Recorded from MIDDLE to LOW and
  // back, slowly, at 60 fps.
  testWidgets('chosen row slides up: MIDDLE -> LOW -> MIDDLE, recorded', (
    tester,
  ) async {
    final selection = await pumpV38(
      tester,
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      onAddStop: () {},
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    final out = Platform.environment['RECORD_SLIDE_UP'];
    var frame = 0;
    Future<void> shoot() async {
      if (out == null) return;
      final boundary =
          tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$out/m${(frame++).toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    final pay = find.byKey(const ValueKey('select-ride-payment'));
    // Choose the 5th ride at FULL (where it can be tapped), then MIDDLE.
    await tester.drag(handle, const Offset(0, -420));
    await v38Frames(tester, 20);
    final fifth = v38CardIds(tester)[4];
    await tester.tap(find.byKey(ValueKey('select-ride-tile-$fifth')));
    for (var i = 0; i < 120 && selection.isQuoting(fifth); i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 17));
    }
    await v38Frames(tester, 10);
    await v38JumpTo(tester, 'middle');
    await v38Frames(tester, 10);
    void visible(String when) {
      final card = visibleCard(tester, fifth);
      final title = tester
          .getRect(find.byKey(const ValueKey('select-ride-small-title')))
          .bottom;
      expect(card.top, greaterThanOrEqualTo(title - 0.5), reason: when);
      expect(
        card.bottom,
        lessThanOrEqualTo(tester.getRect(pay).top + 0.5),
        reason: when,
      );
    }

    visible('middle');
    for (var i = 0; i < 20; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    // Slowly down to LOW (finger), then let it snap.
    final down = v38SheetPixels(tester) - v38Sheet(tester).minChildSize * 874;
    var g = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 60; i++) {
      await g.moveBy(Offset(0, (down + 10) / 60));
      await tester.pump(const Duration(microseconds: 16667));
      visible('down $i');
      await shoot();
    }
    await g.up();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      visible('low $i');
      await shoot();
    }
    // Slowly back up to MIDDLE.
    g = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 60; i++) {
      await g.moveBy(Offset(0, -down / 60));
      await tester.pump(const Duration(microseconds: 16667));
      visible('up $i');
      await shoot();
    }
    await g.up();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      visible('middle again $i');
      await shoot();
    }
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

/// The chosen ride's card as the rider sees it: the one drawn over the list
/// (pushed up / the LOW card) when it is on stage, else the list's own.
Rect visibleCard(WidgetTester tester, String id) {
  final over = find.descendant(
    of: find.byKey(const ValueKey('select-ride-low-row-drag')),
    matching: find.byKey(ValueKey('select-ride-card-$id')),
  );
  if (over.evaluate().isNotEmpty) return tester.getRect(over.first);
  return tester.getRect(
    find.descendant(
      of: find.byKey(const ValueKey('select-ride-list')),
      matching: find.byKey(ValueKey('select-ride-card-$id')),
    ),
  );
}
