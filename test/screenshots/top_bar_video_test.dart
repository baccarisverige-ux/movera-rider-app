// The top box, recorded at 60 fps (real fonts) from the real Choose a ride
// screen. Frames are written only with RECORD_TOP_BAR=<dir>. New rider design (owner 2027-01-02),
// 07-category.png: it shows only the pickup and stands still (before: a
// metro switch to the drop-off every 6 s).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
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

  testWidgets('top box: only the pickup, it stands still, recorded', (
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
    final pickup = find.byKey(
      const ValueKey('select-ride-top-bar-pickup-address'),
    );
    final rest = tester.getTopLeft(pickup);
    void still() {
      expect(tester.getTopLeft(pickup), rest);
      expect(find.textContaining('Malmö'), findsNothing);
      expect(find.byKey(const ValueKey('top-bar-metro-face-1')), findsNothing);
    }

    await tester.pump(const Duration(milliseconds: 5600));
    still();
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

    // 1.5 s at 60 fps around the place of the old switch.
    for (var i = 0; i < 90; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
      still();
    }
    await v38Close(tester);
  });

  // Payment screens D-7 (owner pictures 6a / 6b, deliberate update; was
  // "pay row: Personal -> Business switch, recorded"): the row has no switch
  // any more; its chip only shows the profile and, like the row, opens the
  // full Payment screen. The recording keeps its frames around the tap.
  // Owner 2026-12-25: the chip switches at once; it opened the page before.
  testWidgets('pay row: a tap on the chip switches at once, recorded', (
    tester,
  ) async {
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
    expect(find.byKey(const ValueKey('ride-profile-switch')), findsNothing);
    final chip = find.byKey(const ValueKey('ride-profile-chip-personal'));
    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.text('Personal')),
      findsOneWidget,
    );
    await tester.tap(chip);
    for (var i = 0; i < 40; i++) {
      await shoot();
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.byType(PaymentScreenPage), findsNothing);
    expect(
      find.byKey(const ValueKey('ride-profile-chip-business')),
      findsOneWidget,
    );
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
    final listPosition = tester
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .positions
        .last;
    listPosition.jumpTo(220); // the 5th ride above the pay row, to tap
    await tester.pump(const Duration(milliseconds: 17));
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
    // Down to LOW: the list scrolls with the sheet; the chosen row ends on
    // the pay card (owner's reference: no overlay).
    await slide(640, 24);
    await frames(20);
    expect(
      tester
          .getRect(
            find.descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byKey(ValueKey('select-ride-card-$fifth')),
            ),
          )
          .bottom,
      // Decision 197: the frame stands on the payment line.
      closeTo(v38FrameLine(tester), 1),
    );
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
      final listPosition = tester
          .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
          .controller!
          .positions
          .last;
      listPosition.jumpTo(220); // the 5th ride above the pay row, to tap
      await tester.pump(const Duration(milliseconds: 17));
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

  // Owner's reference (competitor recordings): HIGH with the list at its
  // top (the chosen ride low in the list), then down to MIDDLE (the chosen
  // row is the last row shown, just above the pay row), LOW (alone on the
  // pay card), back to MIDDLE and HIGH. The whole list scrolls with the
  // sheet; finger drags, then the sheet's own snap. Recorded at 60 fps.
  testWidgets(
    'reference @ 375x667: HIGH -> MIDDLE -> LOW -> MIDDLE -> HIGH, recorded',
    (tester) async {
      final selection = await pumpV38(
        tester,
        // iPhone SE: at HIGH with the list at its top the 5th ride is below.
        size: const Size(375, 667),
        pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
        destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
        onAddStop: () {},
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      final out = Platform.environment['RECORD_REFERENCE'];
      var frame = 0;
      Future<void> shoot() async {
        if (out == null) return;
        final boundary =
            tester.renderObject(find.byKey(v38Shot)) as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$out/r${(frame++).toString().padLeft(4, '0')}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          await shoot();
          await tester.pump(const Duration(microseconds: 16667));
        }
      }

      final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
      final pay = find.byKey(const ValueKey('select-ride-payment'));
      // A slow finger drag of [dy] over [steps] frames, then the snap.
      Future<void> slide(double dy, int steps) async {
        final g = await tester.startGesture(tester.getCenter(handle));
        for (var i = 0; i < steps; i++) {
          await g.moveBy(Offset(0, dy / steps));
          await shoot();
          await tester.pump(const Duration(microseconds: 16667));
        }
        await g.up();
        await frames(40);
      }

      Rect card(String id) => tester.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('select-ride-list')),
          // Swapped up from below the view: its own place is off it.
          matching: find.byKey(
            ValueKey('select-ride-card-$id'),
            skipOffstage: false,
          ),
          skipOffstage: false,
        ),
      );

      // HIGH, choose the 5th ride, list back at its top.
      await slide(-420, 20);
      // Scroll to it, choose it, then scroll the list back to its top (the
      // chosen ride hidden below).
      final list = tester
          .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
          .controller!
          .positions
          .last;
      final above = v38CardIds(tester);
      list.jumpTo(220);
      await tester.pump(const Duration(milliseconds: 17));
      // The 5th is built only now: the rows are higher on this phone.
      final ids = {...above, ...v38CardIds(tester)}.toList();
      final fifth = ids[4];
      await tester.ensureVisible(
        find.byKey(ValueKey('select-ride-tile-$fifth')).first,
      );
      await tester.pump(const Duration(milliseconds: 17));
      await tester.tap(find.byKey(ValueKey('select-ride-tile-$fifth')));
      for (var i = 0; i < 120 && selection.isQuoting(fifth); i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 17));
      }
      // Let the chosen row's scroll into view finish first.
      for (var i = 0; i < 90; i++) {
        await tester.pump(const Duration(milliseconds: 17));
      }
      list.jumpTo(0);
      await tester.pump(const Duration(milliseconds: 17));
      expect(list.pixels, 0);
      await frames(30);
      expect(selection.selectedRideId, fifth);
      final high = v38SheetPixels(tester);
      final mid = v38Sheet(tester).snapSizes!.first * 667;
      final low = v38Sheet(tester).minChildSize * 667;
      // To MIDDLE: the chosen row is the last row shown, just above the pay
      // row; the rows above it keep their spacing.
      await slide(high - mid + 4, 50);
      expect(v38SheetPixels(tester), closeTo(mid, 1));
      expect(
        card(fifth).bottom,
        lessThanOrEqualTo(tester.getRect(pay).top + 0.5),
      );
      expect(card(fifth).bottom, greaterThan(tester.getRect(pay).top - 30));
      // To LOW: alone on the pay card.
      await slide(mid - low + 4, 50);
      expect(v38SheetPixels(tester), closeTo(low, 1));
      expect(card(fifth).bottom, closeTo(v38FrameLine(tester), 1));
      // Back to MIDDLE, then HIGH.
      await slide(-(mid - low) - 4, 50);
      expect(v38SheetPixels(tester), closeTo(mid, 1));
      expect(
        card(fifth).bottom,
        lessThanOrEqualTo(tester.getRect(pay).top + 0.5),
      );
      await slide(-(high - mid) - 4, 50);
      expect(v38SheetPixels(tester), closeTo(high, 1));
      await frames(20);
      await v38Close(tester);
    },
  );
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

/// The chosen ride's card as the rider sees it: its row in the list, drawn
/// moved by its swap (its own place may be off the view, so offstage
/// widgets count; the hidden LOW-stop probe is outside the list).
Rect visibleCard(WidgetTester tester, String id) => tester.getRect(
  find.descendant(
    of: find.byKey(const ValueKey('select-ride-list')),
    matching: find.byKey(ValueKey('select-ride-card-$id'), skipOffstage: false),
    skipOffstage: false,
  ),
);
