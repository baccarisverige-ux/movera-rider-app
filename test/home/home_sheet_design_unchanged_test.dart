import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_address_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_for_you.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_place_tabs.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// Home in the new rider design (owner 2027-01-02, "Exact means exact"): its
/// parts at both stops, in design points of 402 x 874, measured on the
/// approved pictures, and one picture (golden) per stop, phone and number of
/// recent places.
///
/// Until then this file pinned the Home of 2026-12 to its own rects; they
/// are in git, with the goldens of that look.
void main() {
  final recentWas = HomeRecentPlaces.enabled;
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  const phones = <(String, Size, double, double)>[
    ('402x874', Size(402, 874), 62, 34),
    ('390x844', Size(390, 844), 47, 34),
    ('320x568', Size(320, 568), 0, 0),
  ];
  const recents = [
    'Arlanda Airport, 190 45 Stockholm-Arlanda',
    'Mall of Scandinavia, Stjärntorget 2, Solna',
    'Odenplan, Stockholm',
  ];
  final parts = <String, Finder>{
    'sheet': find.byKey(const ValueKey('home-sheet-surface')),
    'row': find.byType(HomePlaceTabs),
    'where': find.byKey(const ValueKey('home-where-to')),
    'card': find.byType(HomeAddressCard),
    'below': find.byType(HomeForYou),
    'bar': find.byKey(const ValueKey('home-tab-bar-surface')),
  };
  final shot = GlobalKey();

  for (final (flag, count) in const [(false, 0), (true, 0), (true, 3)]) {
    for (final (name, size, top, bottom) in phones) {
      for (final rest in const ['down', 'full']) {
        final golden = flag
            ? 'home_recent_on_${count}_${name}_$rest'
            : 'home_applebar_${name}_$rest';
        testWidgets('$golden: the design\'s parts and bar; the screen matches '
            'its golden', (tester) async {
          HomeRecentPlaces.enabled = flag;
          SharedPreferences.setMockInitialValues({
            if (count > 0) 'movera_recent_addresses': recents,
          });
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
          tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            RepaintBoundary(
              key: shot,
              child: MoveraScreenUtilInit(
                builder: (_, __) => MaterialApp(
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
          // The stored places are read on a real clock.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          // No promotion row (the demo API sends one).
          AppScope.instance.promotion.value = null;
          await frames(10);
          if (rest == 'full') {
            await tester.tap(find.byTooltip('Toggle home panel').first);
            await frames(15);
          }
          await frames(5);

          final pt = size.width / 402;
          Rect rect(String k) => tester.getRect(parts[k]!.first);
          void at(String what, double got, double want, [double within = .6]) =>
              expect(got, closeTo(want, within), reason: '$golden $what');

          // The bar: 296 x 62, in the middle, 17 over the home indicator
          // and 25 over the edge of a phone without one.
          final bar = rect('bar');
          final gap = bottom == 0 ? 25 * pt : bottom + 17 * pt;
          at('bar left', bar.left, 53 * pt, .01);
          at('bar width', bar.width, 296 * pt, .01);
          at('bar height', bar.height, 62 * pt, .01);
          at('bar bottom', bar.bottom, size.height - gap, .01);

          final sheet = rect('sheet'), where = rect('where');
          final card = rect('card'), row = rect('row');
          at('where left', where.left, 20 * pt);
          // Without the red calendar beside it.
          at('where right', where.right, 319 * pt);
          at('where height', where.height, 60 * pt);
          at('card left', card.left, 20 * pt);
          at('card right', card.right, 382 * pt);
          at('where under the row', where.top, row.bottom + 10 * pt);
          at('card under where', card.top, where.bottom + 14 * pt);
          at(
            'the rest under the card',
            rect('below').top,
            card.bottom + 26 * pt,
          );
          for (var i = 0; i < 3; i++) {
            expect(
              find.byKey(ValueKey('home-recent-$i')),
              i < 2 && count > i ? findsOneWidget : findsNothing,
            );
          }
          if (rest == 'down') {
            at('row at the sheet', row.top, sheet.top);
            at('bar under the card', bar.top, card.bottom + 35 * pt);
            if (name == '402x874') {
              at('sheet top', sheet.top, count > 0 ? 400 : 516.7);
            }
          } else {
            expect(sheet.top, 0);
          }
          await expectLater(
            find.byKey(shot),
            matchesGoldenFile('goldens/$golden.png'),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
