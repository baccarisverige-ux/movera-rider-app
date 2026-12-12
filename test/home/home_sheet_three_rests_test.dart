import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/application/home_sheet_release.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';

/// Home sheet rests. #766's 3 rests (owner 2026-12-07) stay as a pure rule
/// (the code is kept, Rule 21); the sheet itself has 2 stops since APPLEBAR
/// 1.3 (owner 2026-12-08 "Only 2 stops"): down (_sheetMinPixels, from its
/// content) and full. One rest per gesture; 1:1 from the first pixel; a
/// small rubber edge; one haptic per landing; reduce motion respected.
void main() {
  // HOME-RECENT: this file pins today's Home (the journey sections below
  // Plan ahead), so it runs with the Recent flag off.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  group('release rule (pure)', () {
    // Sheet offsets (px of sheet shown) at 402 x 874: low, the 312 stop,
    // full.
    const low = 214.4, mid2 = 564.5, full = 874.0;
    const rests = [low, mid2, full];
    double t(double offset, double v, double origin) =>
        HomeSheetMotion.releaseTarget(offset, v, rests: rests, origin: origin);

    // (start rest, release offset, velocity) -> rest.
    final table = <(double, double, double, double, String)>[
      (low, low + 5, 500, mid2, 'fling up from low -> 312'),
      (low, low + 5, 6000, mid2, 'hard fling from low stops at 312, not full'),
      (low, low + 400, 6000, mid2, 'hard fling past 312 from low: still 312'),
      (mid2, mid2 + 5, 500, full, 'fling up from 312 -> full'),
      (mid2, mid2 - 5, -500, low, 'fling down from 312 -> low'),
      (full, full - 5, -500, mid2, 'fling down from full -> 312'),
      (full, full - 5, -6000, mid2, 'hard fling from full stops at 312'),
      (full, full - 500, -6000, mid2, 'hard fling past 312 from full: 312'),
      (low, low + 60, 0, low, 'small slow drag snaps back'),
      (low, low + 250, 0, mid2, 'slow drag nearer 312 -> 312'),
      (mid2, mid2 + 60, 499, mid2, 'just under 500 px/s: nearest'),
      (full, full - 60, 0, full, 'small slow drag down at full snaps back'),
      (low, low - 18, 0, low, 'rubber edge below low -> low'),
      (full, full + 18, 0, full, 'rubber edge above full -> full'),
    ];
    for (final (origin, offset, v, want, name) in table) {
      test(name, () => expect(t(offset, v, origin), want));
    }

    test('#766 rule (kept, unused): 3 rests, low, the 312 stop, full', () {
      expect(rests, hasLength(3));
      expect(HomeSheetMotion.flingSpeed, 500);
    });

    test('the spring is the measured one and critically damped', () {
      const s = HomeSheetMotion.spring;
      expect(s.stiffness, 827);
      expect(s.damping, 57.5);
      // damping = 2 * sqrt(k * m) within 0.1 %.
      expect(
        s.damping * s.damping / (4 * s.stiffness * s.mass),
        closeTo(1, 0.001),
      );
    });

    test('the spring curve runs 0 -> 1, never back, no overshoot', () {
      const c = HomeSpringCurve();
      expect(c.transform(0), 0);
      expect(c.transform(1), 1);
      var last = 0.0;
      for (var i = 1; i <= 100; i++) {
        final v = c.transform(i / 100);
        expect(v, greaterThanOrEqualTo(last));
        expect(v, lessThanOrEqualTo(1));
        last = v;
      }
      // Most of the way by half the time (a quick settle, no slow tail).
      expect(c.transform(0.5), greaterThan(0.85));
    });
  });

  group('APPLEBAR 1.3: 2 stops (pure)', () {
    // Sheet offsets at 402 x 874 (today's bar): down, full.
    const down = 533.3, full = 874.0;
    const rests = [down, full];
    double t(double offset, double v, double origin) =>
        HomeSheetMotion.releaseTarget(offset, v, rests: rests, origin: origin);
    final table = <(double, double, double, double, String)>[
      (down, down + 5, 500, full, 'flick up from down -> full'),
      (down, down + 5, 6000, full, 'hard flick up from down -> full'),
      (full, full - 5, -500, down, 'flick down from full -> down'),
      (full, full - 5, -6000, down, 'hard flick down from full -> down'),
      (down, down + 60, 0, down, 'still release near down -> down'),
      (down, down + 250, 0, full, 'still release nearer full -> full'),
      (full, full - 60, 0, full, 'still release near full -> full'),
      (full, full - 300, 0, down, 'still release nearer down -> down'),
      (down, down - 18, 0, down, 'rubber edge below down -> down'),
      (full, full + 18, 0, full, 'rubber edge above full -> full'),
    ];
    for (final (origin, offset, v, want, name) in table) {
      test(name, () => expect(t(offset, v, origin), want));
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));
  final barFinder = find.byKey(const ValueKey('home-tab-bar-surface'));
  final homeTab = find.descendant(of: barFinder, matching: find.text('Home'));

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  var haptics = 0;

  Future<void> pumpHome(WidgetTester tester, {bool reduce = false}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    haptics = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(tester.view.reset);
    if (reduce) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    await tester.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(tester, 10);
    if (HomeRecentPlaces.enabled) {
      // The stored places are read on a real clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await frames(tester, 5);
    }
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  }

  double sheetTop(WidgetTester tester) => tester.getRect(sheetFinder).top;

  Offset grab(WidgetTester tester) {
    final r = tester.getRect(sheetFinder);
    return Offset(r.left + 30, r.top + 40);
  }

  // Rest tops at 402 x 874, insets 62/34, today's bar (APPLEBAR 1.3: the
  // down stop from its content; full at 0). HOME-RECENT: with the Recent
  // flag on, the page below Plan ahead is shorter, the Plan ahead picture
  // needs no cut, and the down stop sits 2.8 px higher (0 or 3 places).
  const full = 0.0;
  for (final (recentOn, count, low) in const [
    (false, 0, 334.9),
    (true, 0, 332.1),
    (true, 3, 332.1),
  ]) {
    group(recentOn ? 'Recent on, $count recent' : 'Recent off', () {
      setUp(() {
        HomeRecentPlaces.enabled = recentOn;
        if (count > 0) {
          SharedPreferences.setMockInitialValues({
            'movera_recent_addresses': const [
              'Arlanda Airport, 190 45 Stockholm-Arlanda',
              'Mall of Scandinavia, Stjärntorget 2, Solna',
              'Odenplan, Stockholm',
            ],
          });
        }
      });

      Future<void> fling(WidgetTester tester, double dy, double speed) async {
        await tester.flingFrom(grab(tester), Offset(0, dy), speed);
        await frames(tester, 15);
      }

      testWidgets('launch rests at the down stop', (tester) async {
        await pumpHome(tester);
        expect(sheetTop(tester), closeTo(low, 1));
        // The case is real: the Recent rows (or the old sections) are there.
        expect(
          find.byKey(const ValueKey('home-recent-2'), skipOffstage: false),
          recentOn && count == 3 ? findsOneWidget : findsNothing,
        );
        expect(
          find.byType(HomeJourneySection, skipOffstage: false),
          recentOn ? findsNothing : findsOneWidget,
        );
        await done(tester);
      });

      for (final speed in [600.0, 2000.0, 6000.0]) {
        testWidgets('one fling at $speed px/s moves one rest: down -> full -> '
            'down', (tester) async {
          await pumpHome(tester);
          await fling(tester, -80, speed);
          expect(sheetTop(tester), closeTo(full, 1));
          await fling(tester, 80, speed);
          expect(sheetTop(tester), closeTo(low, 1));
          await done(tester);
        });
      }

      testWidgets('no dead zone: the sheet follows the finger from the start', (
        tester,
      ) async {
        await pumpHome(tester);
        final g = await tester.startGesture(grab(tester));
        for (var k = 1; k <= 8; k++) {
          await g.moveBy(const Offset(0, -5));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(low - sheetTop(tester), closeTo(40, 1.5));
        await g.up();
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(low, 1));
        await done(tester);
      });

      testWidgets('rubber edge at full: at most 18 px, no gap above the bar', (
        tester,
      ) async {
        await pumpHome(tester);
        await fling(tester, -80, 2000);
        // Let the spring's tail end, so the finger does not catch a glide.
        await frames(tester, 20);
        final g = await tester.startGesture(const Offset(200, 400));
        for (var k = 1; k <= 10; k++) {
          await g.moveBy(const Offset(0, -20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(sheetTop(tester), lessThan(-4));
        expect(sheetTop(tester), greaterThanOrEqualTo(-18));
        final surface = tester.getRect(sheetFinder);
        expect(surface.bottom + 24, greaterThanOrEqualTo(874));
        await g.up();
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(full, 1));
        await done(tester);
      });

      testWidgets('reduce motion: no rubber edge at full', (tester) async {
        await pumpHome(tester, reduce: true);
        await tester.tap(find.byTooltip('Toggle home panel'));
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(full, 1));
        final g = await tester.startGesture(const Offset(200, 400));
        for (var k = 1; k <= 10; k++) {
          await g.moveBy(const Offset(0, -20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(sheetTop(tester), closeTo(full, 0.5));
        await g.up();
        await frames(tester, 15);
        await done(tester);
      });

      testWidgets('one haptic per landing, none at launch', (tester) async {
        await pumpHome(tester);
        expect(haptics, 0);
        await fling(tester, -80, 2000);
        expect(haptics, 1);
        await fling(tester, 80, 2000);
        expect(haptics, 2);
        await done(tester);
      });

      testWidgets('a fling lands within 340 ms of release', (tester) async {
        await pumpHome(tester);
        await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
        var ms = 0;
        while ((sheetTop(tester) - full).abs() > 1 && ms < 1000) {
          await tester.pump(const Duration(milliseconds: 10));
          ms += 10;
        }
        expect(ms, lessThanOrEqualTo(340));
        await frames(tester, 10);
        await done(tester);
      });

      testWidgets('back from full lowers the sheet to down', (tester) async {
        await pumpHome(tester);
        await fling(tester, -80, 2000);
        expect(sheetTop(tester), closeTo(full, 1));
        await tester.binding.handlePopRoute();
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(low, 1));
        await done(tester);
      });

      testWidgets('Home on the bar goes to down', (tester) async {
        await pumpHome(tester);
        await fling(tester, -80, 2000);
        await tester.tap(homeTab);
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(low, 1));
        await done(tester);
      });
    });
  }
}
