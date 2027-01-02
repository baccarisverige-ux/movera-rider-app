import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

/// Owner 2026-12-24 (APPROVED-home-sheet; before it the bar was the flat grey
/// #EAEAEB with two thin lines): the "Where to?" bar is white with round ends,
/// and a soft shadow. Owner 2026-12-27 (APPROVED-home-2): one thin even line
/// #DEE0E6, a small soft shadow, "Later" on #FAFAFB without a line.
/// Owner 2026-12-27 (APPROVED-home-3, "Ok"): the bar is a grey rounded box
/// #EFEEF1 (corners 9 pt) without a line; "Later" a clean white rounded
/// square (corners 6.5 pt) with our calendar.
/// New rider design (owner 2027-01-02): the box is white with a silver edge
/// and round corners (19.5 of 402), "Later" the red calendar on its right.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final (lang, width, scale) in const [
    ('en', 402.0, 1.0),
    ('sv', 320.0, 1.0),
    ('fr', 320.0, 1.0),
    ('fr', 320.0, 2.0),
    ('sv', 390.0, 3.12),
  ]) {
    testWidgets('white box, silver edge, red Later: $lang $width text $scale', (
      t,
    ) async {
      // Tests draw shadows as hard blocks: here the real one is measured.
      debugDisableShadows = false;
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      L10n.use(lang);
      addTearDown(() => L10n.use('en'));
      var where = 0, later = 0;
      final shot = GlobalKey();
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) => MaterialApp(
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: shot,
              child: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(scale),
                ),
                child: ColoredBox(
                  color: Colors.white,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: WhereToCard(
                        destinationAddress: null,
                        onDestinationTap: () => where++,
                        onOpenSchedule: () => later++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      final box = t.getRect(find.byType(WhereToCard));
      late ui.Image image;
      late ByteData data;
      late ui.Image big;
      late ByteData bigData;
      await t.runAsync(() async {
        image =
            await (shot.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        data = (await image.toByteData())!;
        big =
            await (shot.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 3);
        bigData = (await big.toByteData())!;
        final out = Platform.environment['WHERE_TO_SHOTS'];
        if (out != null) {
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$out/where-$lang-${width.toInt()}-$scale.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        }
      });
      debugDisableShadows = true;
      Color at(double x, double y) {
        final i = (y.floor() * image.width + x.floor()) * 4;
        return Color.fromARGB(
          255,
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        );
      }

      int fine(double x, double y) =>
          bigData.getUint8(((y * 3).floor() * big.width + (x * 3).floor()) * 4);
      int red(double x, double y) => (at(x, y).r * 255).round();
      // White inside (read from the big picture of 3 per point).
      final cx = box.center.dx;
      for (final dy in const [4.0, 6.0, 9.0]) {
        expect(at(cx, box.top + dy), const Color(0xFFFFFFFF));
      }
      expect(at(cx, box.bottom - 4), const Color(0xFFFFFFFF));
      // A thin silver edge: seen, never dark.
      int darkest(double x, double from) {
        var least = 255;
        for (var y = from - 1.5; y <= from + 1.5; y += 1 / 3) {
          least = math.min(least, fine(x, y));
        }
        return least;
      }

      expect(darkest(box.left + 40, box.top), inInclusiveRange(0xA0, 0xFB));
      expect(darkest(box.right - 40, box.bottom), inInclusiveRange(0xA0, 0xFB));
      // A soft shadow under it.
      expect(red(cx, box.bottom + 3), inInclusiveRange(0xF0, 0xFE));
      // Round corners: the very corner is outside the box, no edge there.
      expect(fine(box.left + 1, box.top + 1), greaterThanOrEqualTo(0xF4));
      // "Later": the red calendar, whole inside the box.
      final icon = t.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('home-schedule-later')),
          matching: find.byType(HomeCalendar),
        ),
      );
      expect(box.contains(icon.topLeft), isTrue);
      expect(box.contains(icon.bottomRight), isTrue);
      var reds = 0;
      for (var y = icon.top; y < icon.bottom; y++) {
        for (var x = icon.left; x < icon.right; x++) {
          final c = at(x, y);
          if (c.r > .85 && c.g > .3 && c.g < .6 && c.b < .5) reds++;
        }
      }
      expect(reds, greaterThan(40), reason: 'its red top');

      // Decision 98: one line at normal text, also on a small phone.
      if (scale == 1) {
        final words = find.descendant(
          of: find.byKey(const ValueKey('home-where-to')),
          matching: find.byType(Text),
        );
        expect(t.getSize(words).height, lessThan(30));
      }

      // Both taps still work.
      await t.tap(find.byKey(const ValueKey('home-where-to')));
      await t.tap(find.byKey(const ValueKey('home-schedule-later')));
      expect((where, later), (1, 1));
    });
  }
}
