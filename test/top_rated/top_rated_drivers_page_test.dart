// Job 22, second screen "Only top-rated drivers" (owner's picture approved
// 2026-12-22; its texts 2026-12-23). The row that opens it:
// top_rated_row_test.dart.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import '../rider_look/trips/page_pictures.dart';

const _pictures = [
  'assets/images/top_rated_hero.webp',
  'assets/images/top_rated_car.webp',
  'assets/images/top_rated_verified.webp',
  'assets/images/top_rated_rated.webp',
  'assets/images/top_rated_best.webp',
  'assets/images/top_rated_support.webp',
];

void main() {
  setUpAll(loadRealFonts);

  final shot = GlobalKey();
  final gotIt = find.byKey(const ValueKey('top-rated-got-it'));
  final back = find.byKey(const ValueKey('top-rated-back'));

  /// Opens the page on top of a first page, as a route.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 907),
    EdgeInsets safe = const EdgeInsets.only(top: 47, bottom: 34),
    double text = 1,
    double dpr = 1,
    String language = 'en',
  }) async {
    L10n.use(language);
    addTearDown(() => L10n.use('en'));
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(language),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: safe,
              viewPadding: safe,
              textScaler: TextScaler.linear(text),
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TopRatedDriversPage(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(TopRatedDriversPage));
    await tester.runAsync(() async {
      for (final path in _pictures) {
        await precacheImage(AssetImage(path), context);
      }
    });
    await precacheAllDrawings(tester);
    await tester.pumpAndSettle();
  }

  Future<ui.Image> capture(double dpr) =>
      (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: dpr);

  for (final language in ['en', 'sv', 'fr']) {
    testWidgets('title, line, four rows and the button ($language)', (
      tester,
    ) async {
      await open(tester, language: language);
      final l = lookupAppLocalizations(Locale(language));
      for (final text in [
        l.topRatedTitle,
        l.topRatedIntro,
        l.topRatedVerifiedTitle,
        l.topRatedVerifiedBody,
        l.topRatedRatedTitle,
        l.topRatedStarsBody,
        l.topRatedBestStayTitle,
        l.topRatedBestStayBody,
        l.topRatedSupportTitle,
        l.topRatedSupportBody,
        l.gotIt,
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"Got it" closes the page', (tester) async {
    await open(tester);
    await tester.tap(gotIt);
    await tester.pumpAndSettle();
    expect(find.byType(TopRatedDriversPage), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('the back arrow closes the page and has a name', (tester) async {
    await open(tester);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(TopRatedDriversPage), findsNothing);
  });

  testWidgets('the kept photo file is still the approved car', (tester) async {
    // SHA-256 of the car's pixels in job-22-screen-new-driver.png (Rules
    // repo), at x 90, y 447, in reading order.
    late final ByteData rgba;
    late final int width, height;
    await tester.runAsync(() async {
      final bytes = await rootBundle.load('assets/images/top_rated_car.webp');
      final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      width = image.width;
      height = image.height;
      rgba = (await image.toByteData())!;
    });
    expect((width, height), (882, 438));
    final car = <int>[];
    for (var i = 0; i < rgba.lengthInBytes; i += 4) {
      final alpha = rgba.getUint8(i + 3);
      if (alpha == 0) continue;
      expect(alpha, 255);
      for (var c = 0; c < 3; c++) {
        car.add(rgba.getUint8(i + c));
      }
    }
    expect(car.length ~/ 3, 280609);
    expect(
      sha256.convert(car).toString(),
      '93513ec9fdc9517d8d4802bf7197dd67d8e873b8ab2cf9806f157d69b541dea5',
    );
  });

  // The rider look (approved 2026-12-24, ov-airport.png): the blue Movera
  // car with a star stands where the photo of the car and the man stood.
  for (final width in [320.0, 390.0, 393.0, 402.0, 430.0]) {
    testWidgets('the blue car with the star is whole, $width wide', (
      tester,
    ) async {
      await open(tester, size: Size(width, 907));
      Rect drawing(String name) => tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is SvgPicture &&
              w.bytesLoader is SvgAssetLoader &&
              (w.bytesLoader as SvgAssetLoader).assetName.endsWith(name) &&
              (w.width ?? 100) > 50,
        ),
      );
      final car = drawing('/car0.svg'), star = drawing('/star.svg');
      // Its own shape (140 x 120), as large as the approved picture.
      expect(car.width / car.height, moreOrLessEquals(140 / 120, epsilon: .01));
      expect(car.width, moreOrLessEquals(210 * math.min(width / 390, 1)));
      // The star is at its upper right; both are on the screen.
      expect(star.center.dx, greaterThan(car.right));
      expect(star.center.dy, lessThan(car.center.dy));
      expect(car.left, greaterThan(0));
      expect(star.right, lessThan(width));
      expect(car.top, greaterThan(tester.getRect(back).bottom));
      for (final old in ['hero', 'car']) {
        expect(
          find.image(AssetImage('assets/images/top_rated_$old.webp')),
          findsNothing,
        );
      }
    });
  }

  for (final (name, size, safe, text) in [
    ('320x568', const Size(320, 568), const EdgeInsets.only(top: 20), 1.0),
    (
      '320x568_text2',
      const Size(320, 568),
      const EdgeInsets.only(top: 20),
      2.0,
    ),
    (
      '390x907_text2',
      const Size(390, 907),
      const EdgeInsets.only(top: 47, bottom: 34),
      2.0,
    ),
  ]) {
    for (final language in ['en', 'sv', 'fr']) {
      testWidgets('$name $language: nothing cut, all reachable', (
        tester,
      ) async {
        await open(
          tester,
          size: size,
          safe: safe,
          text: text,
          language: language,
        );
        expect(tester.takeException(), isNull);
        final l = lookupAppLocalizations(Locale(language));
        // The button stays on the screen; the last row can be scrolled to.
        expect(
          tester.getRect(gotIt).bottom,
          lessThanOrEqualTo(size.height - safe.bottom),
        );
        await tester.scrollUntilVisible(
          find.text(l.topRatedSupportBody),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text(l.topRatedSupportBody)).bottom,
          lessThanOrEqualTo(tester.getRect(gotIt).top),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (name, size, safe, text, dpr) in [
    (
      '390x907',
      const Size(390, 907),
      const EdgeInsets.only(top: 47, bottom: 34),
      1.0,
      3.0,
    ),
    ('320x568', const Size(320, 568), const EdgeInsets.only(top: 20), 1.0, 2.0),
    (
      '390x907_text2',
      const Size(390, 907),
      const EdgeInsets.only(top: 47, bottom: 34),
      2.0,
      1.0,
    ),
  ]) {
    testWidgets('golden: $name', (tester) async {
      await open(tester, size: size, safe: safe, text: text, dpr: dpr);
      // Stored in the phone's own pixels, so the picture is 1:1.
      final image = await tester.runAsync(() => capture(dpr));
      addTearDown(image!.dispose);
      await expectLater(
        image,
        matchesGoldenFile('goldens/top_rated_$name.png'),
      );
    });
  }
}
