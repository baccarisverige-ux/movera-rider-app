import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// While the driver comes, on a phone 320 wide: the plate and the car took
/// the room of the driver's name, which was not to be seen at all, and
/// "2140 trips" broke into "21 / 40".
MatchedDriver _driver(String name) => MatchedDriver(
  id: 'd1',
  firstName: name,
  rating: 4.9,
  tripCount: 2140,
  yearsOnMovera: 3,
  vehicleMake: 'Volvo',
  vehicleModel: 'XC40 Recharge',
  vehicleColor: 'Black',
  plate: 'MVR 204',
);

final _shot = GlobalKey();

Future<void> _pump(
  WidgetTester t,
  double width, {
  String name = 'Alexander',
  String language = 'en',
  double text = 1,
}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 700);
  addTearDown(t.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await t.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: moveraTheme(),
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(
        key: ValueKey('$width $language $text $name'),
        body: RepaintBoundary(
          key: _shot,
          child: ColoredBox(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: DriverOnWayCard(
                driver: _driver(name),
                verified: true,
                now: DateTime(2026, 12, 24),
                onOpenProfile: () {},
                onCall: () {},
                onMore: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pump(const Duration(milliseconds: 100));
}

Future<void> _picture(WidgetTester t, String name) async {
  final box =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await box.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/driver_name/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

RenderParagraph _text(WidgetTester t, Pattern words) =>
    t.renderObject<RenderParagraph>(
      find.descendant(
        of: find.textContaining(words),
        matching: find.byType(RichText),
      ),
    );

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final language in const ['en', 'sv', 'fr']) {
    for (final text in const [1.0, 1.3]) {
      testWidgets('320 wide, $language, text $text: the name, the trips and '
          'the plate are whole', (t) async {
        await _pump(t, 320, language: language, text: text);
        await _picture(t, '320_${language}_$text');
        final name = _text(t, 'Alexander');
        expect(name.didExceedMaxLines, isFalse);
        expect(
          name.size.width,
          greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)),
          reason: 'the name on one line, whole',
        );
        final trips = _text(t, '2140');
        expect(trips.didExceedMaxLines, isFalse);
        final number = trips.text.toPlainText().indexOf('2140');
        expect(
          trips
              .getBoxesForSelection(
                TextSelection(baseOffset: number, extentOffset: number + 4),
              )
              .length,
          1,
          reason: 'the number of trips is not broken',
        );
        expect(find.text('MVR 204'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets(
    '360 and wider: the plate stands right, on the strip under the driver',
    (t) async {
      for (final width in const [360.0, 393.0]) {
        await _pump(t, width, name: 'Elin');
        await _picture(t, '${width.toInt()}');
        final name = t.getRect(find.text('Elin'));
        final plate = t.getRect(find.text('MVR 204'));
        expect(plate.left, greaterThan(name.right));
        // Owner 2026-12-24: the new driver card.
        expect(plate.top, greaterThan(name.bottom));
      }
    },
  );
}
