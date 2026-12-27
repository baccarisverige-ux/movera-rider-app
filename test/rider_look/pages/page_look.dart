// The rider look, page by page: the pictures and the checks every page of
// the look shares. Not a test itself.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../large_text/large_text_audit.dart';
import '../../ride_selection/real_fonts.dart';
import '../look_harness.dart';
import '../menu_banner_contrast.dart';

/// One page of the look.
class LookPage {
  const LookPage(
    this.name,
    this.build, {
    this.before,
    this.after,
    this.sky = RiderSky.page,
    this.overlay = false,
    this.picture = false,
    this.height = 874,
  });

  /// The top is a picture (the menu's banner, APPROVED-menu-page-2): its
  /// colours are read by the page's own test, not as a blue top.
  final bool picture;

  /// Of the picture; a long page is shown whole.
  final double height;

  final String name;
  final Widget Function() build;
  final Future<void> Function()? before;

  /// Taps to the state the picture shows (a sheet opened).
  final Future<void> Function(WidgetTester tester)? after;
  final RiderSky sky;

  /// A page with the fixed top it slides under.
  static const fixed = RiderSky.fixed(59 + RiderFixedTopPage.height);

  /// A sheet over a page: the top is dimmed, its colour is not read.
  final bool overlay;
}

/// The picture's name, language, width and text size.
const lookVariants = [
  ('en', 'en', 402.0, 1.0),
  ('en_large', 'en', 402.0, 2.0),
  ('en_320', 'en', 320.0, 1.0),
  ('sv', 'sv', 402.0, 1.0),
  ('fr', 'fr', 402.0, 1.0),
];

Future<void> pumpLook(
  WidgetTester tester,
  LookPage page, {
  String language = 'en',
  double width = 402,
  double text = 1,
  double inset = 59,
  double height = 874,
}) async {
  SharedPreferences.setMockInitialValues({});
  await page.before?.call();
  phone(tester, width: width, height: height);
  tester.view
    ..padding = FakeViewPadding(top: inset, bottom: 34)
    ..viewPadding = FakeViewPadding(top: inset, bottom: 34);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(platform: TargetPlatform.iOS),
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: page.build(),
      ),
    ),
  );
  await precacheDrawings(tester);
  await _frames(tester);
  await page.after?.call(tester);
  await _frames(tester);
  await _pictures(tester);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Bitmaps are read outside the test's own clock too.
Future<void> _pictures(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
    for (final drawing in find.byType(SvgPicture).evaluate()) {
      final loader = (drawing.widget as SvgPicture).bytesLoader;
      await svg.cache.putIfAbsent(
        loader.cacheKey(drawing),
        () => loader.loadBytes(drawing),
      );
    }
  });
  await tester.pump();
}

Future<Color Function(double x, double y)> readPixels(
  WidgetTester tester,
) async {
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  late ByteData data;
  late int width;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & view.size);
    width = image.width;
    data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
  });
  return (x, y) {
    final at = (y.floor() * width + x.floor()) * 4;
    return Color.fromARGB(
      data.getUint8(at + 3),
      data.getUint8(at),
      data.getUint8(at + 1),
      data.getUint8(at + 2),
    );
  };
}

/// The owner's condition: the blue of the picture from the very top edge.
Future<void> expectBlueTop(
  WidgetTester tester,
  RiderSky sky,
  String when,
) async {
  final at = await readPixels(tester);
  final end = sky.height * (sky.stops?.last ?? 1);
  for (final x in [2.0, 201.0, 399.0]) {
    for (final y in [0.0, 20.0, 58.0]) {
      final want = Color.lerp(
        sky.colors.first,
        sky.colors.last,
        ((y + .5 - sky.full) / (end - sky.full)).clamp(0, 1),
      )!;
      final got = at(x, y);
      bool near(double a, double b) => (a - b).abs() * 255 <= 1.5;
      expect(
        near(got.r, want.r) && near(got.g, want.g) && near(got.b, want.b),
        isTrue,
        reason: '$when, $x x $y: $got, not $want',
      );
    }
  }
}

void lookTests(List<LookPage> pages) {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final page in pages) {
    for (final (name, language, width, text) in lookVariants) {
      testWidgets('${page.name}, $name', (tester) async {
        await pumpLook(
          tester,
          page,
          language: language,
          width: width,
          text: text,
          height: page.height,
        );
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/${page.name}_$name.png'),
        );
      });
    }

    testWidgets('${page.name}: whole words, sv en fr, 320 and 402', (
      tester,
    ) async {
      for (final language in ['sv', 'en', 'fr']) {
        for (final width in [320.0, 402.0]) {
          await pumpLook(tester, page, language: language, width: width);
          expect(tester.takeException(), isNull);
          expect(
            textFaults(tester).map((f) => '$f').toList(),
            isEmpty,
            reason: '$language at $width',
          );
          await tester.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('${page.name}: the largest text, sv en fr, 320 wide', (
      tester,
    ) async {
      for (final language in ['sv', 'en', 'fr']) {
        await pumpLook(
          tester,
          page,
          language: language,
          width: 320,
          text: 3.12,
        );
        expect(tester.takeException(), isNull, reason: language);
        await tester.pumpWidget(const SizedBox());
      }
    });

    if (page.overlay) continue;
    for (final inset in [
      if (!page.picture) ...[59.0, 0.0],
    ]) {
      testWidgets('${page.name}: blue up to the top edge, inset $inset', (
        tester,
      ) async {
        await pumpLook(tester, page, inset: inset);
        final rest = inset > 0;
        // Without a status bar the back button starts at the edge.
        if (rest) {
          await expectBlueTop(tester, page.sky, 'at rest');
          // White again 60 points under the phone's bar (a fixed top has
          // its shadow there).
          if (page.sky == RiderSky.page) {
            final at = await readPixels(tester);
            expect(at(2, inset + 60), Colors.white);
          }
        } else {
          // T14 (owner 2026-12-27): the blue is almost white now, so the
          // edge is checked against the page's own first colour, exactly.
          final got = (await readPixels(tester))(399, 0);
          if (page.sky.isWhite) {
            expect((got.b - got.r) * 255, 0);
          } else {
            final want = page.sky.colors.first;
            for (final (a, b) in [
              (got.r, want.r),
              (got.g, want.g),
              (got.b, want.b),
            ]) {
              expect(
                (a - b).abs() * 255,
                lessThanOrEqualTo(1.5),
                reason: '$got',
              );
            }
            expect(want, isNot(Colors.white));
          }
        }
        final style = SystemChrome.latestStyle!;
        expect(style.statusBarIconBrightness, Brightness.dark);
        expect(style.statusBarBrightness, Brightness.light);
        final lists = find.byType(Scrollable);
        if (!rest || lists.evaluate().isEmpty) return;
        final finger = await tester.startGesture(const Offset(200, 500));
        await finger.moveBy(const Offset(0, 40));
        await finger.moveBy(const Offset(0, 160));
        await tester.pump();
        await expectBlueTop(tester, page.sky, 'pulled down');
        await finger.moveBy(const Offset(0, -420));
        await tester.pump();
        await expectBlueTop(tester, page.sky, 'scrolled');
        await finger.up();
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('${page.name}: touch areas and contrast', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLook(tester, page);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(
        tester,
        meetsGuideline(
          // The menu: its banner button is proved on its own pixels.
          page.name.startsWith('menu')
              ? menuContrastGuideline
              : textContrastGuideline,
        ),
      );
      handle.dispose();
    });
  }
}
