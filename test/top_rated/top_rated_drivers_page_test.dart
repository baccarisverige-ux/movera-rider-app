// Job 22, second screen "Only top-rated drivers" (owner's picture approved
// 2026-12-22). The page is built but NOT linked: two of its sentences are
// parked by the owner because they are not true yet.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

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
        l.topRatedParkedVerifiedBody,
        l.topRatedRatedTitle,
        l.topRatedParkedStarsBody,
        l.topRatedBestStayTitle,
        l.topRatedParkedBestStayBody,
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

  testWidgets('the car is the approved car, pixel for pixel', (tester) async {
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

  for (final width in [390.0, 393.0, 402.0, 430.0]) {
    testWidgets('the picture is 1:1 on a 3x phone, $width wide', (
      tester,
    ) async {
      await open(tester, size: Size(width, 907), dpr: 3);
      final car = tester.getRect(
        find.image(const AssetImage('assets/images/top_rated_car.webp')),
      );
      // One picture pixel on one screen pixel, on whole screen pixels.
      expect(car.width * 3, moreOrLessEquals(882, epsilon: .01));
      expect(car.height * 3, moreOrLessEquals(438, epsilon: .01));
      for (final edge in [car.left * 3, car.top * 3]) {
        expect(edge, moreOrLessEquals(edge.roundToDouble(), epsilon: .01));
      }
      // And what is drawn on the screen is the approved car itself.
      final different = await tester.runAsync(() async {
        final screen = await capture(3);
        final drawn = (await screen.toByteData())!;
        final bytes = await rootBundle.load('assets/images/top_rated_car.webp');
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final approved = (await codec.getNextFrame()).image;
        final want = (await approved.toByteData())!;
        final x0 = (car.left * 3).round(), y0 = (car.top * 3).round();
        var count = 0;
        for (var y = 0; y < approved.height; y++) {
          for (var x = 0; x < approved.width; x++) {
            final w = (y * approved.width + x) * 4;
            if (want.getUint8(w + 3) == 0) continue;
            final d = ((y + y0) * screen.width + x + x0) * 4;
            for (var c = 0; c < 3; c++) {
              if (want.getUint8(w + c) != drawn.getUint8(d + c)) {
                count++;
                break;
              }
            }
          }
        }
        screen.dispose();
        return count;
      });
      expect(different, 0);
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

  test('parked: no other file in lib knows the page', () {
    // Owner 2026-12-22: the page may not be linked or reachable, also not by
    // a hidden route, until the parked sentences are true or changed.
    const page =
        'lib/features/top_rated/presentation/top_rated_drivers_page.dart';
    final users = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.path.replaceAll(r'\', '/') != page)
        .where((f) {
          final source = f.readAsStringSync();
          return source.contains('top_rated_drivers_page') ||
              source.contains('TopRatedDriversPage');
        })
        .map((f) => f.path);
    expect(users, isEmpty);
  });
}
