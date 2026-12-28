import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'look_harness.dart';
import 'plain_drawings.dart';

/// One picture test: the language, the width and the size of the text.
typedef LookCase = ({String name, Locale locale, double width, double scale});

const lookCases = <LookCase>[
  (name: 'en', locale: Locale('en'), width: 402, scale: 1),
  (name: 'sv', locale: Locale('sv'), width: 402, scale: 1),
  (name: 'fr', locale: Locale('fr'), width: 402, scale: 1),
  (name: 'large_text', locale: Locale('en'), width: 402, scale: 2),
  (name: '320', locale: Locale('en'), width: 320, scale: 1),
];

final lookShot = GlobalKey();

Future<void> pumpLook(WidgetTester tester, LookCase c, Widget page) async {
  phone(tester, width: c.width);
  // The app's words come from its own language, not from the page's locale.
  L10n.use(c.locale.languageCode);
  addTearDown(() => L10n.use('en'));
  await precachePlainDrawings(tester);
  await tester.pumpWidget(
    RepaintBoundary(
      key: lookShot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: moveraTheme(),
        locale: c.locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(top: 59, bottom: 34),
            textScaler: TextScaler.linear(c.scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pumpAndSettle();
}

/// The colours at the left edge at y = 0, 20 and 58: under the clock.
Future<List<Color>> topColors(WidgetTester tester) async {
  final box =
      lookShot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await box.toImage();
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    return [
      for (final y in [0, 20, 58])
        () {
          final at = (y * image.width + 4) * 4;
          return Color.fromARGB(
            bytes.getUint8(at + 3),
            bytes.getUint8(at),
            bytes.getUint8(at + 1),
            bytes.getUint8(at + 2),
          );
        }(),
    ];
  }))!;
}
