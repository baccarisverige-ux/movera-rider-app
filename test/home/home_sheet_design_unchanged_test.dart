import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

import 'bar_place_174.dart';

/// Measured on main 992df805 with this same set-up (its stops 1, 3 and
/// 4 = low, the 312 stop and full): [left, top, right, bottom].
const mainRects = <String, Map<String, Map<String, List<double>>>>{
  '402x874': {
    'low': {
      'sheet': [0.0, 659.6029556650246, 402.0, 1533.6029556650246],
      'where': [24.384, 683.4029556650246, 281.517125, 744.231527093596],
      'chips': [51.5056, 791.0512315270935, 124.2556, 804.0512315270935],
      'plan': [19.296, 766.7187192118226, 382.704, 1037.1006403940887],
      'journey': [19.296, 1046.7878325123154, 382.704, 1273.6239408866995],
      'bar': [
        59.1744,
        775.3326108374383,
        342.82559999999995,
        831.3891625615763,
      ],
    },
    '312': {
      'sheet': [0.0, 309.45935960591135, 402.0, 1183.4593596059112],
      'where': [24.384, 367.0155172413793, 281.517125, 427.84408866995074],
      'chips': [51.5056, 466.6637931034483, 124.2556, 479.6637931034483],
      'plan': [19.296, 497.6402356425436, 382.704, 768.0221568248096],
      'journey': [19.296, 777.7093489430363, 382.704, 1004.5454573174205],
      'bar': [
        59.1744,
        775.3326108374383,
        342.82559999999995,
        831.3891625615763,
      ],
    },
    'full': {
      'sheet': [0.0, 0.0, 402.0, 874.0],
      'where': [24.384, 118.53773399014777, 281.517125, 179.3663054187192],
      'chips': [51.5056, 218.18600985221678, 124.2556, 231.18600985221678],
      'plan': [19.296, 249.05300492610834, 382.704, 519.4349261083744],
      'journey': [19.296, 529.1221182266011, 382.704, 755.9582266009853],
      'bar': [
        59.1744,
        775.3326108374383,
        342.82559999999995,
        831.3891625615763,
      ],
    },
  },
  '390x844': {
    'low': {
      'sheet': [0.0, 635.7950738916256, 390.0, 1479.7950738916256],
      'where': [23.68, 659.5950738916256, 273.0175, 718.2807881773399],
      'chips': [
        49.992000000000004,
        763.8812807881774,
        120.617,
        775.8812807881774,
      ],
      'plan': [18.72, 740.4354679802956, 371.28, 998.3422660098522],
      'journey': [18.72, 1007.6969458128079, 371.28, 1226.5800985221676],
      'bar': [57.408, 747.552315270936, 332.59200000000004, 801.6847290640394],
    },
    '312': {
      'sheet': [0.0, 291.8177339901479, 390.0, 1135.8177339901479],
      'where': [23.68, 348.52413793103455, 273.0175, 407.2098522167488],
      'chips': [
        49.992000000000004,
        444.8103448275863,
        120.617,
        456.8103448275863,
      ],
      'plan': [18.72, 474.60263372306, 371.28, 732.5094317526167],
      'journey': [18.72, 741.8641115555724, 371.28, 960.747264264932],
      'bar': [57.408, 747.552315270936, 332.59200000000004, 801.6847290640394],
    },
    'full': {
      'sheet': [0.0, 0.0, 390.0, 844.0],
      'where': [23.68, 116.69044334975369, 273.0175, 175.37615763546796],
      'chips': [
        49.992000000000004,
        212.97665024630544,
        120.617,
        224.97665024630544,
      ],
      'plan': [18.72, 242.6983251231527, 371.28, 500.6051231527094],
      'journey': [18.72, 509.95980295566505, 371.28, 728.8429556650246],
      'bar': [57.408, 747.552315270936, 332.59200000000004, 801.6847290640394],
    },
  },
  '320x568': {
    'low': {
      'sheet': [0.0, 405.99, 320.0, 973.99],
      'where': [19.573333333333334, 429.79, 223.37124999999995, 477.49],
      'chips': [41.16266666666667, 516.34, 99.04000000000002, 526.34],
      'plan': [15.360000000000001, 497.94, 304.64, 708.54],
      'journey': [15.360000000000001, 716.19, 304.64, 894.19],
      'bar': [47.104000000000006, 497.382, 272.89599999999996, 541.65],
    },
    '312': {
      'sheet': [0.0, 162.45000000000005, 320.0, 730.45],
      'where': [
        19.573333333333334,
        214.80000000000007,
        223.37124999999995,
        262.50000000000006,
      ],
      'chips': [
        41.16266666666667,
        293.3500000000001,
        99.04000000000002,
        303.3500000000001,
      ],
      'plan': [
        15.360000000000001,
        317.7026191458107,
        304.64,
        528.3026191458107,
      ],
      'journey': [
        15.360000000000001,
        535.9526191458107,
        304.64,
        713.9526191458107,
      ],
      'bar': [47.104000000000006, 497.382, 272.89599999999996, 541.65],
    },
    'full': {
      'sheet': [0.0, 0.0, 320.0, 568.0],
      'where': [
        19.573333333333334,
        107.21999999999998,
        223.37124999999995,
        154.92,
      ],
      'chips': [
        41.16266666666667,
        185.76999999999998,
        99.04000000000002,
        195.76999999999998,
      ],
      'plan': [15.360000000000001, 210.11999999999998, 304.64, 420.72],
      'journey': [15.360000000000001, 428.37, 304.64, 606.37],
      'bar': [47.104000000000006, 497.382, 272.89599999999996, 541.65],
    },
  },
};

/// Plan job 12 (owner 2026-12-22, the new "Later" calendar): the icon and
/// its gap are 14.5 + 6 pt; main's were 18 + 4 design points of the screen's
/// width. The "Where to?" field takes that difference; nothing else moves.
/// Decision 97 (owner 2026-12-22, round ends): "Later" stands 5 design points
/// further in, so the field ends that much earlier.
Rect _withNewLaterIcon(String part, Rect main, double width) => part == 'where'
    ? Rect.fromLTRB(
        main.left,
        main.top,
        // APPROVED-home-3 (owner 2026-12-27): the white Later square is
        // 2 x 2.5 pt (design) wider, so the words end that much sooner.
        main.right + (22 - 5) * width / 375 - 20.5 - 2 * 2.5 * width / 375,
        main.bottom,
      )
    : main;

/// The owner's photos (402 x 874 pt, 2026-12-07): the sheet's top edge
/// at each of the old rests, measured on the photos (kept as the record).
// ignore: unreachable_from_main
const ownerPhotoTops = <String, double>{
  'low': 659.67,
  '312': 309.67,
  'full': 0,
};

/// Home sheet. Until APPLEBAR the 3 rests were pinned EXACTLY to main
/// (owner 2026-12-07 "Exact, no mm difference"; [mainRects] above are kept
/// as the record). APPLEBAR 1.3 (owner 2026-12-08, "Only 2 stops", "Make
/// first stop like that" IMG_9670/9671) changes the stops on purpose:
/// - down: the parts keep main's sizes and sides; the whole Plan ahead card
///   is shown, ending 12 pt above the bar top (or the sheet stops at 65 %
///   of the screen); the bar is exactly main's;
/// - full: the sheet top, the parts' sides and sizes and the bar are main's
///   (the page may shrink its picture as on main to fit the 12 pt gap);
/// and each stop is pinned by a new golden (the old goldens are kept).
void main() {
  // HOME-RECENT: the first loop pins today's Home pixel for pixel (flag
  // off, the old goldens); the last loop pins the Home riders will see
  // (flag on, 0 and 3 recent places) with its own goldens.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  // The "Your month" card names the month and draws its weeks: the
  // goldens are December 2026, not the month the tests run in.
  setUp(() => HomeJourneySection.debugClock = () => DateTime(2026, 12, 12));
  tearDown(() => HomeJourneySection.debugClock = null);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
  const rests = ['down', 'full'];
  final parts = <String, Finder>{
    'sheet': find.byKey(const ValueKey('home-sheet-surface')),
    'where': find.byKey(const ValueKey('home-where-to')),
    'chips': find.text('Set Home'),
    'plan': find.byType(AdvanceBookingCard),
    'journey': find.byType(HomeJourneySection),
    'bar': find.byKey(const ValueKey('home-tab-bar-surface')),
  };
  final shot = GlobalKey();

  for (final (name, size, top, bottom) in phones) {
    for (final rest in rests) {
      testWidgets('APPLEBAR design @ $name, rest $rest: main\'s parts and '
          'bar; the down stop shows the whole Plan ahead card 12 pt above '
          'the bar; the screen matches its golden', (tester) async {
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
        // As the owner's photos: no promotion row (the demo API sends one).
        AppScope.instance.promotion.value = null;
        await frames(10);
        if (rest == 'full') {
          await tester.tap(find.byTooltip('Toggle home panel').first);
          await frames(15);
        }
        await frames(5);
        Rect rect(String k) => tester.getRect(parts[k]!.first);
        final main = mainRects[name]![rest == 'down' ? 'low' : 'full']!;
        Rect mainRect(String k) => _withNewLaterIcon(
          k,
          Rect.fromLTRB(main[k]![0], main[k]![1], main[k]![2], main[k]![3]),
          size.width,
        );
        // The bar never moves: main's, as the owner changed it 2026-12-26.
        expect(
          rect('bar'),
          rectMoreOrLessEquals(
            barSince174(mainRect('bar'), screen: size.height, inset: bottom),
            epsilon: 1e-6,
          ),
          reason: '$name $rest bar',
        );
        for (final k in ['where', 'chips', 'plan', 'journey']) {
          final got = rect(k);
          final want = mainRect(k);
          expect(got.left, want.left, reason: '$name $rest $k left');
          expect(
            got.right,
            closeTo(want.right, 1e-6),
            reason: '$name $rest $k right',
          );
          if (k == 'where' || k == 'chips') {
            expect(got.height, closeTo(want.height, 1e-9), reason: k);
          }
        }
        final bar = rect('bar');
        // The bar's visible top (the rect is already the drawn one).
        final visibleTop = bar.top;
        if (rest == 'down') {
          final sheetTop = rect('sheet').top;
          final plan = rect('plan');
          expect(sheetTop, greaterThanOrEqualTo(size.height * 0.35 - 0.6));
          if ((plan.bottom - (visibleTop - 12)).abs() > 0.6) {
            // Owner "Hide card on small phones": the short stop, the chips
            // end 12 pt above the bar and no card shows above it.
            final row = tester.getRect(
              find.byKey(const ValueKey('home-saved-places-row')),
            );
            expect(row.bottom, closeTo(visibleTop - 12, 0.6));
            expect(plan.top, greaterThanOrEqualTo(visibleTop - 12 - 0.6));
          }
          // ignore: avoid_print
          print(
            'DESIGN $name down: sheet top ${sheetTop.toStringAsFixed(1)} '
            '(main low ${main['sheet']![1].toStringAsFixed(1)}), plan bottom '
            '${plan.bottom.toStringAsFixed(1)}, bar top '
            '${visibleTop.toStringAsFixed(1)}',
          );
        } else {
          expect(rect('sheet').top, 0);
          expect(
            rect('where'),
            rectMoreOrLessEquals(mainRect('where'), epsilon: 1e-6),
            reason: '$name full',
          );
          expect(rect('chips'), mainRect('chips'), reason: '$name full');
        }
        await expectLater(
          find.byKey(shot),
          matchesGoldenFile('goldens/home_applebar_${name}_$rest.png'),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }

  for (final count in const [0, 3]) {
    for (final (name, size, top, bottom) in phones) {
      for (final rest in rests) {
        testWidgets('Recent on, $count recent @ $name, rest $rest: main\'s '
            'bar and parts above; the down stop rule; the screen matches its '
            'golden', (tester) async {
          HomeRecentPlaces.enabled = true;
          if (count > 0) {
            SharedPreferences.setMockInitialValues({
              'movera_recent_addresses': const [
                'Arlanda Airport, 190 45 Stockholm-Arlanda',
                'Mall of Scandinavia, Stjärntorget 2, Solna',
                'Odenplan, Stockholm',
              ],
            });
          }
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
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          AppScope.instance.promotion.value = null;
          await frames(10);
          if (rest == 'full') {
            await tester.tap(find.byTooltip('Toggle home panel').first);
            await frames(15);
          }
          await frames(5);
          expect(parts['journey']!, findsNothing);
          expect(
            find.byKey(const ValueKey('home-recent-places')),
            count > 0 ? findsOneWidget : findsNothing,
          );
          Rect rect(String k) => tester.getRect(parts[k]!.first);
          final main = mainRects[name]![rest == 'down' ? 'low' : 'full']!;
          Rect mainRect(String k) => _withNewLaterIcon(
            k,
            Rect.fromLTRB(main[k]![0], main[k]![1], main[k]![2], main[k]![3]),
            size.width,
          );
          expect(
            rect('bar'),
            rectMoreOrLessEquals(
              barSince174(mainRect('bar'), screen: size.height, inset: bottom),
              epsilon: 1e-6,
            ),
            reason: '$name $rest bar',
          );
          for (final k in ['where', 'chips', 'plan']) {
            expect(rect(k).left, mainRect(k).left, reason: '$k left');
            expect(
              rect(k).right,
              closeTo(mainRect(k).right, 1e-6),
              reason: '$k right',
            );
          }
          final visibleTop = rect('bar').top;
          if (rest == 'down') {
            expect(
              rect('sheet').top,
              greaterThanOrEqualTo(size.height * 0.35 - 0.6),
            );
            final plan = rect('plan');
            if ((plan.bottom - (visibleTop - 12)).abs() > 0.6) {
              final row = tester.getRect(
                find.byKey(const ValueKey('home-saved-places-row')),
              );
              expect(row.bottom, closeTo(visibleTop - 12, 0.6));
              expect(plan.top, greaterThanOrEqualTo(visibleTop - 12 - 0.6));
            }
          } else {
            expect(rect('sheet').top, 0);
            expect(
              rect('where'),
              rectMoreOrLessEquals(mainRect('where'), epsilon: 1e-6),
              reason: '$name full',
            );
            expect(rect('chips'), mainRect('chips'), reason: '$name full');
          }
          await expectLater(
            find.byKey(shot),
            matchesGoldenFile(
              'goldens/home_recent_on_${count}_${name}_$rest.png',
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          debugDefaultTargetPlatformOverride = null;
        });
      }
    }
  }
}
