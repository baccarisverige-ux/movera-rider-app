// Fable order HOME-RECENT step 0 (owner 2026-12-12, MOCKUP ONLY): Home's
// places section in look 2 (rows in one soft white card). "Recent" for a
// rider with history, "Popular" (the country's list) for a new one, the old
// sections when neither; and edge pictures (one place, a long name, large
// text). Live Home, 402 x 874, the app's fonts.
// The rules run always; the pictures are opt-in (Poppins is not bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/home/home_places_step0_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

import 'package:movera_rider/l10n/l10n.dart';

final String? _poppins = Platform.environment['POPPINS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', '400Regular'),
    ('Poppins_500', '500Medium'),
    ('Poppins_600', '600SemiBold'),
    ('Poppins_700', '700Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins_$file.ttf')))).load();
  }
  // Texts with the platform's default font (the tab bar): the app's own
  // bundled Roboto stands in for the system font a test does not have.
  for (final family in [
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    'Roboto',
  ]) {
    await (FontLoader(family)
          ..addFont(
            Future.value(bytes('assets/google_fonts/Roboto-Regular.ttf')),
          )
          ..addFont(
            Future.value(bytes('assets/google_fonts/Roboto-Medium.ttf')),
          ))
        .load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

const _se = [
  'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
  'Stockholm Central, Centralplan 15, Stockholm',
  'Gamla stan, Stockholm',
];
const _fr = [
  'Aéroport Charles de Gaulle, Terminal 2E, Roissy-en-France',
  'Aéroport d’Orly, Orly',
  'Gare de Lyon, Place Louis-Armand, Paris',
];
const _recent = [
  'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
  'Mall of Scandinavia, Stjärntorget 2, Solna',
  'Odenplan, Stockholm',
];
const _titles = {
  'en': ('Recent', 'Popular'),
  'sv': ('Senaste', 'Populära'),
  'fr': ('Récents', 'Populaires'),
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
    HomeJourneySection.debugClock = () => DateTime(2026, 12, 12);
  });
  tearDown(() {
    HomeJourneySection.debugRecentLook = null;
    HomeJourneySection.debugRecent = const [];
    HomeJourneySection.debugRecentPopular = false;
    HomeJourneySection.debugRecentTitle = 'Recent';
    HomeJourneySection.debugClock = null;
    L10n.use('en');
  });

  group('which section Home shows (Fable step 0 rules)', () {
    test('a. one recent place or more: Recent only, never mixed', () {
      expect(
        homePlacesSectionFor(recent: const ['Odenplan'], popular: _se),
        HomePlacesSection.recent,
      );
    });
    test('b. no recent place: Popular', () {
      expect(
        homePlacesSectionFor(recent: const [], popular: _se),
        HomePlacesSection.popular,
      );
      expect(
        homePlacesSectionFor(recent: const ['  '], popular: _fr),
        HomePlacesSection.popular,
      );
    });
    test('c. neither: the old sections stay (Rule 21)', () {
      expect(
        homePlacesSectionFor(recent: const [], popular: const []),
        HomePlacesSection.old,
      );
    });
    test('the name is the address up to its first comma', () {
      final p = splitRecentAddress('Gare de Lyon, Place Louis-Armand, Paris');
      expect(p.name, 'Gare de Lyon');
      expect(p.detail, 'Place Louis-Armand, Paris');
      expect(splitRecentAddress('Odenplan').detail, '');
    });
  });

  // (name, language, popular, places, text scale)
  final cases = <(String, String, bool, List<String>, double)>[
    ('popular_se_en', 'en', true, _se, 1),
    ('popular_se_sv', 'sv', true, _se, 1),
    ('popular_fr_fr', 'fr', true, _fr, 1),
    ('popular_fr_en', 'en', true, _fr, 1),
    ('recent_en', 'en', false, _recent, 1),
    ('recent_one_en', 'en', false, const ['Odenplan, Stockholm'], 1),
    (
      'recent_long_name_en',
      'en',
      false,
      const [
        'Karolinska Universitetssjukhuset Solna, Akutmottagningen Entré A, Eugeniavägen 3, Solna',
        'Odenplan, Stockholm',
      ],
      1,
    ),
    ('recent_large_text_en', 'en', false, _recent, 1.3),
  ];

  final shot = GlobalKey();
  for (final (name, language, popular, places, scale) in cases) {
    testWidgets('Home places step 0: $name', skip: _poppins == null, (
      tester,
    ) async {
      debugDisableShadows = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      L10n.use(language);
      HomeJourneySection.debugRecentLook = RecentPlacesLook.card;
      HomeJourneySection.debugRecent = places;
      HomeJourneySection.debugRecentPopular = popular;
      final titles = _titles[language]!;
      HomeJourneySection.debugRecentTitle = popular ? titles.$2 : titles.$1;
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        RepaintBoundary(
          key: shot,
          child: MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        ),
      );
      Future<void> frames(int n) async {
        for (var i = 0; i < n; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await frames(10);
      AppScope.instance.promotion.value = null;
      await frames(10);
      await tester.tap(find.byTooltip(L10n.current.homeTogglePanel).first);
      await frames(15);
      await precacheShownImages(tester);
      await frames(5);
      final section = find.byKey(const ValueKey('home-recent-places'));
      expect(section, findsOneWidget);
      await tester.ensureVisible(section);
      await frames(5);
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/home_places_${name}_402x874.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }
}
