// Owner 2026-12-12 (MOCKUP ONLY): Home's "Your month" card and "Start your
// journey" cards, as they are and in three redesign options (A flat list,
// B soft cards, C minimal), drawn from the live Home (402 x 874, the sheet
// open, the app's fonts), with the same data: December, 15 rides, 3 439 kr.
// Opt-in (the screen's Poppins is not bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/home/home_journey_mockup_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_options.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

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
    HomeJourneySection.debugStats = MonthRideStats(
      month: DateTime(2026, 12),
      rides: 15,
      spent: const [Money(343900, 'SEK')],
      ridesPerWeek: const [3, 5, 2, 4, 1],
      electricRides: 3,
    );
  });
  tearDown(() {
    HomeJourneySection.debugRecentLook = null;
    HomeJourneySection.debugRecent = const [];
    HomeJourneySection.debugLook = null;
    HomeJourneySection.debugStats = null;
    HomeJourneySection.debugClock = null;
  });

  final shot = GlobalKey();
  final recentLooks = <String, RecentPlacesLook>{
    'recent_rows': RecentPlacesLook.rows,
    'recent_card': RecentPlacesLook.card,
    'recent_tiles': RecentPlacesLook.tiles,
  };
  final looks = <String, HomeJourneyLook?>{
    'now': null,
    'A_flat_list': HomeJourneyLook.a,
    'B_soft_cards': HomeJourneyLook.b,
    'C_minimal': HomeJourneyLook.c,
  };

  for (final name in [...looks.keys, ...recentLooks.keys]) {
    final look = looks[name];
    testWidgets('Home journey mockup: $name', skip: _poppins == null, (
      tester,
    ) async {
      debugDisableShadows = false;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      HomeJourneySection.debugLook = look;
      final recent = recentLooks[name];
      HomeJourneySection.debugRecentLook = recent;
      if (recent != null) {
        HomeJourneySection.debugRecent = const [
          'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
          'Mall of Scandinavia, Stjärntorget 2, Solna',
          'Odenplan, Stockholm',
        ];
      }
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(tester.view.reset);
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
      await tester.tap(find.byTooltip('Toggle home panel').first);
      await frames(15);
      await precacheShownImages(tester);
      await frames(5);
      final section = find.byType(HomeJourneySection);
      expect(section, findsOneWidget);
      await tester.ensureVisible(section);
      await frames(5);
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/home_journey_${name}_402x874.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }
}
