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

/// Home sheet, 2 stops (owner 2026-12-06, Fable plan + correction "stops =
/// MIDDLE + FULL"): the sheet rests only at today's middle stop and at
/// full; one fling goes middle <-> full; 1:1 from the first pixel; a small
/// rubber edge; a haptic when it settles; reduce motion respected.
void main() {
  group('release rule (pure)', () {
    const mid = 300.0, full = 874.0;
    double t(double offset, double v) =>
        HomeSheetMotion.releaseTarget(offset, v, middle: mid, full: full);

    test('a slow release goes to full from half way, else middle', () {
      expect(t(mid, 0), mid);
      expect(t(mid + 286, 0), mid); // p 0.498
      expect(t(mid + 287, 0), full); // p 0.5
      expect(t(full, 0), full);
      expect(t(full - 100, 499), full);
      expect(t(mid + 100, -499), mid);
    });

    test('a fling of 500 px/s or more goes in its direction', () {
      expect(t(mid + 5, 500), full);
      expect(t(mid + 5, 6000), full);
      expect(t(full - 5, -500), mid);
      expect(t(full - 5, -6000), mid);
      // Against the position: the fling wins.
      expect(t(full - 50, -800), mid);
      expect(t(mid + 50, 800), full);
    });

    test('outside the stops (rubber edge): back to the nearer stop', () {
      expect(t(mid - 18, 0), mid);
      expect(t(full + 18, 0), full);
      expect(t(mid - 18, -3000), mid);
      expect(t(full + 18, 3000), full);
    });

    test('open is past half way', () {
      expect(HomeSheetMotion.isOpen(mid, mid, full), isFalse);
      expect(HomeSheetMotion.isOpen(mid + 287, mid, full), isFalse);
      expect(HomeSheetMotion.isOpen(mid + 288, mid, full), isTrue);
      expect(HomeSheetMotion.isOpen(full, mid, full), isTrue);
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

  // Today's middle stop top at 402 x 874, insets 62/34 (the v3e spec), and
  // full at y = 0.
  const middle = 548.3;
  const full = 0.0;

  /// A slow drag by [dy] in 10 steps, held still, then released.
  Future<void> slowDrag(WidgetTester tester, double dy) async {
    final g = await tester.startGesture(grab(tester));
    for (var k = 1; k <= 10; k++) {
      await g.moveBy(Offset(0, dy / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await frames(tester, 15);
  }

  testWidgets('launch rests at the middle stop', (tester) async {
    await pumpHome(tester);
    expect(sheetTop(tester), closeTo(middle, 1));
    await done(tester);
  });

  testWidgets('a slow drag past half way goes to full; under half back to '
      'middle', (tester) async {
    await pumpHome(tester);
    await slowDrag(tester, -(middle - full) * 0.4);
    expect(sheetTop(tester), closeTo(middle, 1), reason: 'under half');
    await slowDrag(tester, -(middle - full) * 0.6);
    expect(sheetTop(tester), closeTo(full, 1), reason: 'past half');
    await slowDrag(tester, (middle - full) * 0.4);
    expect(sheetTop(tester), closeTo(full, 1), reason: 'small drag down');
    await slowDrag(tester, (middle - full) * 0.6);
    expect(sheetTop(tester), closeTo(middle, 1), reason: 'past half down');
    await done(tester);
  });

  for (final speed in [600.0, 2000.0, 6000.0]) {
    testWidgets('one fling at $speed px/s goes middle -> full -> middle', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.flingFrom(grab(tester), const Offset(0, -80), speed);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(full, 1));
      await tester.flingFrom(grab(tester), const Offset(0, 80), speed);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(middle, 1), reason: 'never below');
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
    // The finger moved 40: so did the sheet (the touch slop is given back).
    expect(middle - sheetTop(tester), closeTo(40, 1.5));
    await g.up();
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(middle, 1));
    await done(tester);
  });

  testWidgets('rubber edge: below middle at most 18 px, then back', (
    tester,
  ) async {
    await pumpHome(tester);
    final g = await tester.startGesture(grab(tester));
    for (var k = 1; k <= 10; k++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final pulled = sheetTop(tester) - middle;
    expect(pulled, greaterThan(4));
    expect(pulled, lessThan(18.5));
    await g.up();
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(middle, 1));
    await done(tester);
  });

  testWidgets('rubber edge at full: at most 18 px, no gap above the bar', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
    await frames(tester, 15);
    final g = await tester.startGesture(const Offset(200, 400));
    for (var k = 1; k <= 10; k++) {
      await g.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(sheetTop(tester), lessThan(-4));
    expect(sheetTop(tester), greaterThanOrEqualTo(-18));
    // The white page still reaches the screen bottom.
    final surface = tester.getRect(sheetFinder);
    expect(surface.bottom + 24, greaterThanOrEqualTo(874));
    await g.up();
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(full, 1));
    await done(tester);
  });

  testWidgets('reduce motion: no rubber edge', (tester) async {
    await pumpHome(tester, reduce: true);
    final g = await tester.startGesture(grab(tester));
    for (var k = 1; k <= 10; k++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(sheetTop(tester), closeTo(middle, 0.5));
    await g.up();
    await frames(tester, 15);
    await done(tester);
  });

  testWidgets('one haptic per landing, none at launch', (tester) async {
    await pumpHome(tester);
    expect(haptics, 0);
    await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
    await frames(tester, 15);
    expect(haptics, 1);
    await tester.flingFrom(grab(tester), const Offset(0, 80), 2000);
    await frames(tester, 15);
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

  testWidgets('back at full and Home on the bar go to middle; back at '
      'middle changes nothing', (tester) async {
    await pumpHome(tester);
    await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
    await frames(tester, 15);
    await tester.binding.handlePopRoute();
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(middle, 1), reason: 'back');
    await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
    await frames(tester, 15);
    await tester.tap(homeTab);
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(middle, 1), reason: 'Home tab');
    await done(tester);
  });

  testWidgets('the grab line goes to full', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('Toggle home panel'));
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(full, 1));
    await done(tester);
  });
}
