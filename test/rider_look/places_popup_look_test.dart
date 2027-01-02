// The red pin page (Home's saved places) in the rider look (owner approved
// 2026-12-24; new rider design 2027-01-02, 15-sparade-platser.png): goldens,
// white up to the very top edge, one drawing per kind of place.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  Future<void> open(
    WidgetTester t, {
    String lang = 'en',
    Size size = const Size(402, 874),
    double text = 1,
    double top = 59,
    List<({String title, String type, String address})> others = const [
      (title: 'Gym', type: 'gym', address: 'Street 3, Town'),
    ],
    required Future<void> Function() look,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugDisableShadows = false;
    L10n.use(lang);
    phone(t, width: size.width, height: size.height);
    final pad = FakeViewPadding(top: top, bottom: top > 0 ? 34 : 0);
    t.view.padding = pad;
    t.view.viewPadding = pad;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    late BuildContext ctx;
    try {
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: moveraTheme(),
            locale: Locale(lang),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (c) {
                ctx = c;
                return const Scaffold(backgroundColor: Color(0xFFDDE8DD));
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      PlacesPopup.open(
        ctx,
        places: popupPlaces(
          home: 'Street 1, Town',
          work: 'Street 2, Town',
          others: others,
        ),
        recent: const [
          'Town Centre, Station Square, Town',
          'Town Hospital, Street 6-10, Town',
          'Science Park, Street 33, Town',
        ],
      ).ignore();
      await t.pumpAndSettle();
      await precacheDrawings(t);
      await precacheShownImages(t);
      await t.pump();
      await look();
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
      L10n.use('en');
    }
  }

  for (final (name, lang, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('320', 'en', Size(320, 693), 1.0),
    ('large_text', 'fr', Size(402, 874), 2.0),
  ]) {
    testWidgets('red pin page: $name', (t) async {
      await open(
        t,
        lang: lang,
        size: size,
        text: text,
        look: () => expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/places_popup_$name.png'),
        ),
      );
    });
  }

  for (final top in const [59.0, 0.0]) {
    testWidgets('white goes up to the edge, status bar $top', (t) async {
      await open(
        t,
        top: top,
        look: () async {
          final at = await paintedPixels(t);
          // New rider design: all white.
          expect(at(6, 0), isPaint(Colors.white), reason: 'y=0');
          if (top > 0) {
            expect(at(6, 40), isPaint(Colors.white), reason: 'y=40');
          }
          expect(at(6, top + 60), isPaint(Colors.white), reason: 'bottom');
          // The bottom edge is straight: white in the very corner.
          final panel = t.getRect(find.byKey(const ValueKey('places-popup')));
          expect(at(1, panel.bottom - 2), isPaint(Colors.white));
        },
      );
    });
  }

  // New rider design: Home's own white pill, the pin in a light grey chip.
  testWidgets('the open button is the white pill, the red pin in its grey '
      'chip, arrow up', (t) async {
    await open(
      t,
      look: () async {
        final chip = t.getRect(find.byKey(const ValueKey('home-places')));
        final at = await paintedPixels(t);
        expect(
          at(chip.right - 8, chip.center.dy),
          isPaint(const Color(0xFFF3F4F6)),
        );
        final arrow = t.widget<HomeGlyphIcon>(
          find.byKey(const ValueKey('home-places-up')),
        );
        expect(arrow.color, HomeDesign.icon);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('home-top-capsule')),
            matching: find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is RedPinPainter,
            ),
          ),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('every kind of place has its own drawing', (t) async {
    const kinds = {
      'mall': RiderSticker.mall,
      'school': RiderSticker.school,
      'airport': RiderSticker.plane,
      'family': RiderSticker.people,
      'restaurant': RiderSticker.food,
      'other': RiderSticker.pin,
    };
    await open(
      t,
      size: const Size(402, 1400),
      others: [
        for (final k in kinds.keys) (title: k, type: k, address: 'Street 9'),
      ],
      look: () async {
        Finder row(String key, RiderSticker sticker) => find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: _drawing(sticker),
        );
        for (final MapEntry(:key, :value) in kinds.entries) {
          expect(
            row('places-popup-place-custom-$key', value),
            findsOneWidget,
            reason: key,
          );
        }
        for (final (key, sticker) in const [
          ('places-popup-place-home-Home', RiderSticker.home),
          ('places-popup-place-work-Work', RiderSticker.work),
        ]) {
          expect(row(key, sticker), findsOneWidget, reason: key);
        }
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/places_popup_kinds.png'),
        );
      },
    );
  });
}

Finder _drawing(RiderSticker sticker) => find.byWidgetPredicate(
  (w) => w is RiderStickerIcon && w.sticker == sticker,
);
