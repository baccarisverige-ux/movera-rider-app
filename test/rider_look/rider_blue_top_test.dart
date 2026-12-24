// The owner's strongest wish (2026-12-24): the blue goes behind the status
// bar up to the very top edge, also while the page scrolls or bounces, and
// never a white strip. These tests read the painted pixels.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

const _phone = Size(402, 874);

Widget _page(double inset, {RiderSky sky = RiderSky.page}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  home: MediaQuery(
    data: MediaQueryData(
      size: _phone,
      padding: EdgeInsets.only(top: inset),
    ),
    child: Scaffold(
      backgroundColor: Colors.white,
      body: RiderBlueTop(
        sky: sky,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            for (var i = 0; i < 30; i++)
              const ColoredBox(
                color: Color(0xFF000000),
                child: SizedBox(height: 80),
              ),
          ],
        ),
      ),
    ),
  ),
);

Future<Color Function(double x, double y)> _pixels(WidgetTester tester) async {
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  late ByteData data;
  late int width;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & _phone);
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

Matcher _isColor(Color want) => predicate<Color>((got) {
  bool near(double a, double b) => (a - b).abs() * 255 <= 1.5;
  return near(got.r, want.r) && near(got.g, want.g) && near(got.b, want.b);
}, 'the colour $want');

Color _blueAt(double y) =>
    Color.lerp(const Color(0xFFEAF3FE), Colors.white, y / (500 / 3))!;

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = _phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> expectBlueTop(WidgetTester tester, String when) async {
    final at = await _pixels(tester);
    for (final x in [2.0, 201.0, 399.0]) {
      for (final y in [0.0, 20.0, 58.0]) {
        expect(at(x, y), _isColor(_blueAt(y + .5)), reason: '$when: $x, $y');
      }
    }
  }

  for (final inset in [59.0, 0.0]) {
    testWidgets('the blue starts at the top edge, inset $inset', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(_page(inset));
      await expectBlueTop(tester, 'at rest');
    });

    testWidgets('pulled down past its end: no white strip, inset $inset', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(_page(inset));
      final finger = await tester.startGesture(const Offset(200, 300));
      await finger.moveBy(const Offset(0, 40));
      await finger.moveBy(const Offset(0, 200));
      await tester.pump();
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
        lessThan(-20),
      );
      await expectBlueTop(tester, 'bouncing');
      await finger.up();
      await tester.pumpAndSettle();
      await expectBlueTop(tester, 'back at rest');
    });
  }

  testWidgets('scrolled up: rows go away under the blue, not over the clock', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(_page(59));
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await expectBlueTop(tester, 'scrolled');
    final at = await _pixels(tester);
    expect(at(200, 62), _isColor(const Color(0xFF000000)));
  });

  testWidgets('the menu page has its own blue, 0xE6F1FE to 0xF6FAFF', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(_page(59, sky: RiderSky.menuPage));
    final at = await _pixels(tester);
    const height = 850 / 3;
    for (final y in [0.0, 20.0, 58.0]) {
      expect(
        at(200, y),
        _isColor(
          Color.lerp(
            const Color(0xFFE6F1FE),
            const Color(0xFFF6FAFF),
            (y + .5) / (height * .7),
          )!,
        ),
      );
    }
  });

  testWidgets('dark clock and icons, and no bar of its own on Android', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(_page(59));
    final style = SystemChrome.latestStyle!;
    expect(style.statusBarBrightness, Brightness.light);
    expect(style.statusBarIconBrightness, Brightness.dark);
    expect(style.statusBarColor, Colors.transparent);
  });

  testWidgets('during a page change both pages keep the blue at the top', (
    tester,
  ) async {
    phone(tester);
    final nav = GlobalKey<NavigatorState>();
    Widget body() =>
        const Scaffold(body: RiderBlueTop(child: SizedBox.expand()));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: body(),
      ),
    );
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => body()));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 70));
      final at = await _pixels(tester);
      for (final x in [2.0, 100.0, 201.0, 300.0, 399.0]) {
        final got = at(x, 0);
        // The page under is dimmed a little by the change: blue, never white.
        expect((got.b - got.r) * 255, greaterThan(15), reason: '$x: $got');
      }
    }
    await tester.pumpAndSettle();
  });
}
