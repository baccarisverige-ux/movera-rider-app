// The Home sheet in the rider look (owner approved 2026-12-24): goldens at
// the LOW stop and at full, and the blue up to the very top edge at full.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

Future<void> precacheMoreDrawings(WidgetTester t) async {
  await t.runAsync(() async {
    for (final drawing in RiderDrawing.values) {
      final loader = SvgAssetLoader(drawing.asset);
      await svg.cache.putIfAbsent(
        loader.cacheKey(null),
        () => loader.loadBytes(null),
      );
    }
  });
  await t.pump();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_recent_addresses': const [
        'Example Station, Long Street 2, Town',
        'Example Square, Town',
      ],
    });
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  Future<void> open(
    WidgetTester t, {
    required String lang,
    required Size size,
    required double text,
    required double top,
    required bool full,
    required Future<void> Function() look,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugDisableShadows = false;
    Home.opensAtLow = true;
    L10n.use(lang);
    phone(t, width: size.width, height: size.height);
    final pad = FakeViewPadding(top: top, bottom: top > 0 ? 34 : 0);
    t.view.padding = pad;
    t.view.viewPadding = pad;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) => MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            navigatorKey: moveraNavigatorKey,
            home: const Home(),
          ),
        ),
      );
      await frames(25);
      if (full) {
        for (var d = 0; d < 2; d++) {
          await t.timedDrag(
            find.byKey(const ValueKey('home-where-to')),
            Offset(0, -size.height * .8),
            const Duration(milliseconds: 300),
            warnIfMissed: false,
          );
          await frames(15);
        }
      }
      await precacheDrawings(t);
      await precacheShownImages(t);
      await frames(2);
      await look();
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
      Home.opensAtLow = false;
      L10n.use('en');
    }
  }

  for (final (name, lang, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('large_text', 'en', Size(402, 874), 1.6),
    ('320', 'fr', Size(320, 568), 1.0),
  ]) {
    for (final full in [false, true]) {
      testWidgets('Home ${full ? 'full' : 'low'}, $name', (t) async {
        await open(
          t,
          lang: lang,
          size: size,
          text: text,
          top: size.height > 600 ? 59 : 0,
          full: full,
          look: () => expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              'goldens/home_${full ? 'full' : 'low'}_$name.png',
            ),
          ),
        );
      });
    }
  }

  for (final top in [59.0, 0.0]) {
    testWidgets('full: the light blue is at the very top edge, inset $top', (
      t,
    ) async {
      await open(
        t,
        lang: 'en',
        size: const Size(402, 874),
        text: 1,
        top: top,
        full: true,
        look: () async {
          final at = await paintedPixels(t);
          for (final x in [2.0, 100.0]) {
            for (final y in [0.0, 20.0, 58.0]) {
              expect(
                at(x, y),
                isPaint(homeSheetTopBlueAt(y)),
                reason: 'x $x, y $y',
              );
            }
          }
        },
      );
    });
  }

  // Owner 2026-12-25: this sheet had the old line icons (TestFlight 165).
  for (final (name, lang, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('fr_320_large', 'fr', Size(320, 568), 1.6),
  ]) {
    testWidgets('What place do you want to save, $name', (t) async {
      await open(
        t,
        lang: lang,
        size: size,
        text: text,
        top: size.height > 600 ? 59 : 0,
        full: true,
        look: () async {
          await t.ensureVisible(find.text(L10n.current.placeAdd).first);
          await t.pump();
          await t.tap(find.text(L10n.current.placeAdd).first);
          for (var i = 0; i < 12; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(find.text(L10n.current.homeWhatPlaceToSave), findsOneWidget);
          await precacheMoreDrawings(t);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/home_what_place_$name.png'),
          );
        },
      );
    });
  }

  testWidgets('low: the light blue starts at the sheet\'s own top edge', (
    t,
  ) async {
    await open(
      t,
      lang: 'en',
      size: const Size(402, 874),
      text: 1,
      top: 59,
      full: false,
      look: () async {
        final sheet = t.getRect(
          find.byKey(const ValueKey('home-sheet-surface')),
        );
        final at = await paintedPixels(t);
        expect(
          at(201, sheet.top.ceilToDouble() + 2),
          isPaint(homeSheetTopBlueAt(2)),
        );
      },
    );
  });
}
