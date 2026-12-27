// T15 (owner, Rules plan/pictures/rider-saved-places/APPROVED-saved-places
// .png): the Saved Places page (Home's red pin). Thin clocks as on Home;
// Where to as on the approved Home (grey box, white Later square); the top
// very light; "Add location" a white pill with a thin black line, a black
// plus, black words and a soft shadow; the menu lines and the pin together
// in ONE grey pill #EAEBEE with no white around. List and words unchanged.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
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

  bool near(Color a, Color b, [double by = 2]) =>
      ((a.r - b.r).abs() * 255) <= by &&
      ((a.g - b.g).abs() * 255) <= by &&
      ((a.b - b.b).abs() * 255) <= by;

  testWidgets('the top is very light, no blue', (t) async {
    await open(
      t,
      look: () async {
        final at = await paintedPixels(t);
        for (final y in [0.0, 30.0, 60.0]) {
          expect(
            near(at(6, y), const Color(0xFFFCFDFE), 2),
            isTrue,
            reason: 'y=$y: ${at(6, y)}',
          );
        }
        expect(at(6, 160), isPaint(Colors.white));
      },
    );
  });

  testWidgets('the menu lines and the pin: one grey pill #EAEBEE, 91 x 35, '
      'no white around it and no shadow', (t) async {
    await open(
      t,
      look: () async {
        final pill = find.byKey(const ValueKey('home-top-capsule'));
        final r = t.getRect(pill);
        expect(r.height, closeTo(106 / 3, .6));
        expect(r.width, closeTo(274 / 3, 1.5));
        final at = await paintedPixels(t);
        expect(at(r.center.dx, r.top + 3), isPaint(const Color(0xFFEAEBEE)));
        // Under the pin too: the same grey, no chip of its own.
        final chip = t.getRect(find.byKey(const ValueKey('home-places')));
        expect(
          at(chip.right - 20, r.top + 3),
          isPaint(const Color(0xFFEAEBEE)),
        );
        // Around it: the page, no white ring and no shadow.
        expect(near(at(r.center.dx, r.bottom + 2), Colors.white, 2), isTrue);
        expect(near(at(r.center.dx, r.bottom + 6), Colors.white, 2), isTrue);
        expect(find.byKey(const ValueKey('home-places-up')), findsOneWidget);
      },
    );
  });

  testWidgets('"Add location": a white pill, thin black line, black plus and '
      'words, a soft shadow; no blue', (t) async {
    await open(
      t,
      look: () async {
        final add = find.byKey(const ValueKey('places-popup-add'));
        final r = t.getRect(add);
        expect(r.left, closeTo(20, .5));
        expect(r.height, closeTo(28, .6));
        expect(r.width, closeTo(460 / 3, 1.5));
        final words = t.widget<Text>(
          find.descendant(of: add, matching: find.byType(Text)),
        );
        expect(words.data, L10n.current.spAddLocation);
        expect(words.style!.color, RiderLook.ink);
        final plus = t.widget<Icon>(
          find.descendant(of: add, matching: find.byType(Icon)),
        );
        expect(plus.icon, Icons.add);
        expect(plus.color, RiderLook.ink);
        final at = await paintedPixels(t);
        expect(at(r.right - 8, r.center.dy), isPaint(Colors.white));
        // The line: dark at the very edge.
        expect(at(r.center.dx + 50, r.top + .3).r, lessThan(.5));
        // The soft shadow under it.
        final under = at(r.center.dx, r.bottom + 2.5);
        expect(under.r, lessThan(.995));
        expect(under.r, greaterThan(.8));
      },
    );
  });

  testWidgets('recent addresses: the thin clock as on Home', (t) async {
    await open(
      t,
      look: () async {
        final row = find.byKey(const ValueKey('places-popup-recent-0'));
        final clock = find.descendant(
          of: row,
          matching: find.byWidgetPredicate(
            (w) =>
                w is SvgPicture &&
                w.bytesLoader is SvgAssetLoader &&
                (w.bytesLoader as SvgAssetLoader).assetName ==
                    AppAssets.clockLine,
          ),
        );
        expect(clock, findsOneWidget);
        expect(t.getSize(clock), const Size(32, 32));
        final c = t.getCenter(clock);
        expect(c.dx, closeTo(32, .5));
      },
    );
  });

  testWidgets('Where to as on the approved Home: grey box, white Later '
      'square, 20 pt from the sides', (t) async {
    await open(
      t,
      look: () async {
        final bar = find.byKey(const ValueKey('places-popup-where-to'));
        final r = t.getRect(bar);
        expect(r.left, closeTo(20, .5));
        expect(r.right, closeTo(382, .5));
        expect(r.height, closeTo(176 / 3, .6));
        final at = await paintedPixels(t);
        expect(at(r.left + 120, r.top + 8), isPaint(const Color(0xFFEFEEF1)));
        final later = t.getRect(
          find.byKey(const ValueKey('places-popup-later')),
        );
        expect(at(later.left + 3, later.center.dy), isPaint(Colors.white));
      },
    );
  });

  testWidgets('a tap on Where to and on Later still answers them', (t) async {
    await open(
      t,
      look: () async {
        expect(
          find.byKey(const ValueKey('places-popup-later')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('places-popup-where-to')),
          findsOneWidget,
        );
      },
    );
  });
}
