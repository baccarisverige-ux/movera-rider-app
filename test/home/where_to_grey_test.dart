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

import '../ride_selection/real_fonts.dart';

/// Owner 2026-12-22 (decision 97): the "Where to?" bar has the flat grey of
/// the selected Home button, round ends and a very light grey outline.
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
    testWidgets('grey, outline, round ends: $lang $width text $scale', (
      t,
    ) async {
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
      await t.runAsync(() async {
        image =
            await (shot.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        data = (await image.toByteData())!;
        final out = Platform.environment['WHERE_TO_SHOTS'];
        if (out != null) {
          final big =
              await (shot.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 3);
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$out/where-$lang-${width.toInt()}-$scale.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        }
      });
      Color at(double x, double y) {
        final i = (y.floor() * image.width + x.floor()) * 4;
        return Color.fromARGB(
          255,
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        );
      }

      // The flat grey, up to the outline: no white edge in between.
      for (final dy in const [3.0, 5.0, 8.0]) {
        expect(at(box.center.dx, box.top + dy), const Color(0xFFEBEBEB));
      }
      // The 1 pt outline can fall between two pixels: darker than the grey
      // inside, never darker than #D9D9D9.
      final edge = [
        for (final dy in const [-0.5, 0.5, 1.5])
          (at(box.center.dx, box.top + dy).r * 255).round(),
      ].reduce((a, b) => a < b ? a : b);
      expect(edge, inInclusiveRange(0xD9, 0xE8));
      // No shadow, and round ends: the corners are the white sheet.
      expect(at(box.center.dx, box.bottom + 3), Colors.white);
      expect(at(box.left + 6, box.top + 6), Colors.white);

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
