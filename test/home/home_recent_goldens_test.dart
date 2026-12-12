// HOME-RECENT goldens (owner 2026-12-12): Home at 402 x 874 with the sheet
// open, Recent with 0 / 1 / 3 places, a long name and large text, in en,
// sv and fr. Drawn in the app's fonts (Poppins is not bundled), so opt-in:
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/home/home_recent_goldens_test.dart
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
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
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

const _three = [
  'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
  'Mall of Scandinavia, Stjärntorget 2, Solna',
  'Odenplan, Stockholm',
];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  tearDown(() {
    HomeJourneySection.debugClock = null;
    L10n.use('en');
  });

  // (state, recent places, text scale)
  final states = <(String, List<String>, double)>[
    ('0', const [], 1),
    ('1', const ['Odenplan, Stockholm'], 1),
    ('3', _three, 1),
    (
      'long',
      const [
        'Karolinska Universitetssjukhuset Solna Akutmottagningen Entré A '
            'Eugeniavägen, Solna',
        'Odenplan, Stockholm',
      ],
      1,
    ),
    ('large', _three, 1.3),
  ];
  final shot = GlobalKey();

  for (final language in ['en', 'sv', 'fr']) {
    for (final (state, recent, scale) in states) {
      testWidgets(
        'Home Recent golden: $state, $language',
        skip: _poppins == null,
        (tester) async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'movera_recent_addresses': recent,
          });
          FindingDriverController.active = null;
          AppScope.instance.ride
            ..rideId = null
            ..status = RideStatus.idle
            ..suppressRestore = false;
          HomeJourneySection.debugClock = () => DateTime(2026, 12, 12);
          L10n.use(language);
          debugDisableShadows = false;
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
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
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          AppScope.instance.promotion.value = null;
          await frames(10);
          await tester.tap(find.byTooltip(L10n.current.homeTogglePanel).first);
          await frames(15);
          await precacheShownImages(tester);
          await frames(5);
          final section = find.byKey(const ValueKey('home-recent-places'));
          if (section.evaluate().isNotEmpty) {
            await tester.ensureVisible(section);
            await frames(5);
          }
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(shot),
            matchesGoldenFile(
              'goldens/home_recent_${state}_${language}_402x874.png',
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
          debugDisableShadows = true;
        },
      );
    }
  }

  // Owner 2026-12-12: up to ten places; only the Recent card scrolls, never
  // the page, on every phone and at large text. Ten places, sheet fully up,
  // the list at its top, then scrolled to its end.
  final ten = [for (var i = 1; i <= 10; i++) 'Place $i, Street $i, Stockholm'];
  for (final (label, size, top, bottom, rows, scale) in [
    ('se', const Size(375, 667), 20.0, 0.0, _three, 1.0),
    ('ten', const Size(402, 874), 62.0, 34.0, ten, 1.0),
    ('ten_se', const Size(375, 667), 20.0, 0.0, ten, 1.0),
    ('ten_large', const Size(402, 874), 62.0, 34.0, ten, 1.3),
  ]) {
    for (final scrolled in [false, true]) {
      final state = scrolled ? 'scrolled' : 'top';
      final w = size.width.toInt();
      final h = size.height.toInt();
      testWidgets(
        'Home Recent golden: $label ${w}x$h, list $state, en',
        skip: _poppins == null,
        (tester) async {
          SharedPreferences.setMockInitialValues(<String, Object>{
            'movera_recent_addresses': rows,
          });
          FindingDriverController.active = null;
          AppScope.instance.ride
            ..rideId = null
            ..status = RideStatus.idle
            ..suppressRestore = false;
          L10n.use('en');
          debugDisableShadows = false;
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
          tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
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
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          AppScope.instance.promotion.value = null;
          await frames(10);
          await tester.tap(find.byTooltip(L10n.current.homeTogglePanel).first);
          await frames(15);
          await precacheShownImages(tester);
          await frames(5);
          final list = find.byKey(const ValueKey('home-recent-list'));
          expect(list, findsOneWidget);
          if (scrolled) {
            for (var k = 0; k < 6; k++) {
              await tester.timedDrag(
                list,
                const Offset(0, -400),
                const Duration(milliseconds: 300),
              );
              await frames(8);
            }
            // The thin bar fades out after the drag.
            await frames(30);
          }
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(shot),
            matchesGoldenFile(
              'goldens/home_recent_${label}_${state}_en_${w}x$h.png',
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
          debugDisableShadows = true;
        },
      );
    }
  }
}
