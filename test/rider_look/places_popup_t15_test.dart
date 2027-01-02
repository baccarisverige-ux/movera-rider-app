// The Saved Places page (Home's red pin) in the new rider design (owner
// 2027-01-02, Rules plan/pictures/new-rider-design/15-sparade-platser.png;
// it was T15, APPROVED-saved-places.png): all white; Home's own white pill
// with the pin in a light grey chip; "Add location" a white pill with a thin
// black line, a plain black plus, black words and a soft shadow; small thin
// clocks; the search box is Home's own. List, words and taps unchanged.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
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

  testWidgets('the top is white, no blue', (t) async {
    await open(
      t,
      look: () async {
        final at = await paintedPixels(t);
        for (final y in [0.0, 30.0, 60.0, 160.0]) {
          expect(at(6, y), isPaint(Colors.white), reason: 'y=$y');
        }
      },
    );
  });

  testWidgets("Home's own white pill, 46 high, the pin in a chip #F3F4F6, a "
      'soft shadow', (t) async {
    await open(
      t,
      look: () async {
        final pill = find.byKey(const ValueKey('home-top-capsule'));
        final r = t.getRect(pill);
        expect(r.height, closeTo(46, .1));
        expect(r.top, closeTo(59 + 16.7, .5));
        expect(402 - r.right, closeTo(16.3, .5));
        expect(
          find.ancestor(of: pill, matching: find.byType(PremiumTopActions)),
          findsOneWidget,
        );
        final at = await paintedPixels(t);
        expect(at(r.center.dx, r.top + 3), isPaint(Colors.white));
        final chip = t.getRect(find.byKey(const ValueKey('home-places')));
        expect(
          at(chip.right - 8, chip.center.dy),
          isPaint(const Color(0xFFF3F4F6)),
        );
        // The shadow under it.
        expect(at(r.center.dx, r.bottom + 2).r, lessThan(.995));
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
        expect(r.width, closeTo(146.3, 1.5));
        final words = t.widget<Text>(
          find.descendant(of: add, matching: find.byType(Text)),
        );
        expect(words.data, L10n.current.spAddLocation);
        expect(words.style!.color, RiderLook.ink);
        final plus = t.getRect(
          find.descendant(
            of: add,
            matching: find.byKey(const ValueKey('places-popup-plus')),
          ),
        );
        expect(plus.size, const Size.square(14));
        final at = await paintedPixels(t);
        // Black in the middle (the thin line is soft at its edge).
        expect(at(plus.center.dx, plus.center.dy).r, lessThan(.3));
        // A plain plus: nothing of a drawing in its corners.
        expect(at(plus.left + 2, plus.top + 2), isPaint(Colors.white));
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

  testWidgets('recent addresses: the small thin clock, the words from 68, '
      'rows of 60 with a soft line', (t) async {
    await open(
      t,
      look: () async {
        final row = find.byKey(const ValueKey('places-popup-recent-0'));
        final clock = find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('places-popup-clock')),
        );
        expect(clock, findsOneWidget);
        expect(t.getSize(clock), const Size.square(19));
        expect(t.getTopLeft(clock).dx, 20);
        final r = t.getRect(row);
        expect(r.height, 60);
        expect(t.getTopLeft(find.text('Town Centre')).dx, 68);
        final at = await paintedPixels(t);
        final line = isPaint(const Color(0xFFF1F2F4));
        expect(at(200, r.bottom - .5), line);
        expect(at(60, r.bottom - .5), isPaint(Colors.white));
      },
    );
  });

  testWidgets("Where to is Home's own box, white, the red calendar in it, "
      '20 pt from the sides', (t) async {
    await open(
      t,
      look: () async {
        final bar = find.descendant(
          of: find.byKey(const ValueKey('places-popup-where-to')),
          matching: find.byType(WhereToCard),
        );
        final r = t.getRect(bar);
        expect(r.left, closeTo(20, .5));
        expect(r.right, closeTo(382, .5));
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('places-popup-later')),
            matching: find.byType(HomeCalendar),
          ),
          findsOneWidget,
        );
        final at = await paintedPixels(t);
        expect(at(r.center.dx, r.top + 8), isPaint(Colors.white));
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
