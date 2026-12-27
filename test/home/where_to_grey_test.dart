import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';

import '../ride_selection/real_fonts.dart';

/// Owner 2026-12-24 (APPROVED-home-sheet; before it the bar was the flat grey
/// #EAEAEB with two thin lines): the "Where to?" bar is white with round ends,
/// and a soft shadow. Owner 2026-12-27 (APPROVED-home-2): one thin even line
/// #DEE0E6, a small soft shadow, "Later" on #FAFAFB without a line.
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
    testWidgets('white, one thin line, round ends: $lang $width text $scale', (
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
      // White, flat up to the edge.
      final cx = box.center.dx;
      for (final dy in const [4.0, 6.0, 9.0]) {
        expect(at(cx, box.top + dy), const Color(0xFFFFFFFF));
      }
      // One thin line at the edge, above and below the same (read from the
      // big picture of 3 per point), then white.
      expect(fine(cx, box.top + 0.2), inInclusiveRange(0xDC, 0xEA));
      expect(fine(cx, box.bottom - 0.2), inInclusiveRange(0xDC, 0xEA));
      expect(fine(cx, box.top + 1.5), 0xFF);
      // A soft shadow, and round ends (a square corner has the line here).
      expect(red(cx, box.bottom + 3), inInclusiveRange(0xF0, 0xFE));
      expect(fine(box.left + 2, box.top + 0.2), greaterThanOrEqualTo(0xF4));
      // "Later" on its own light grey, just left of the calendar.
      final icon = t.getRect(find.byType(LaterCalendarIcon));
      expect(at(icon.left - 3, icon.center.dy), const Color(0xFFFAFAFB));

      // Decision 98: one line at normal text, also on a small phone.
      if (scale == 1) {
        final words = find.descendant(
          of: find.byKey(const ValueKey('home-where-to')),
          matching: find.byType(Text),
        );
        expect(t.getSize(words).height, lessThan(30));
      }

      // "Later" stands whole inside the round end; both taps still work.
      final word = t.getRect(
        find.descendant(
          of: find.byKey(const ValueKey('home-schedule-later')),
          matching: find.byType(Text),
        ),
      );
      expect(word.right, lessThan(box.right - 12));
      await t.tap(find.byKey(const ValueKey('home-where-to')));
      await t.tap(find.byKey(const ValueKey('home-schedule-later')));
      expect((where, later), (1, 1));
    });
  }
}
