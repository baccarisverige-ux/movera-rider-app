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
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home sheet, 2 stops (owner 2026-12-06; rewritten from the v3e four-stop
/// spec): today's middle stop and full, no auto-move, the grab line goes to
/// full. The tab bar never moves.
void main() {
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
  final whereTo = find.byKey(const ValueKey('home-where-to'));
  final handle = find.byTooltip('Toggle home panel');
  final homeTab = find.descendant(of: barFinder, matching: find.text('Home'));

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  var haptics = 0;
  var appPops = 0;

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(402, 874),
    double top = 62,
    double bottom = 34,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    haptics = 0;
    appPops = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics++;
        if (call.method == 'SystemNavigator.pop') appPops++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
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

  // A point on the sheet to grab: the Where to? bar, or the sheet's top
  // edge region when the bar is off the sheet's visible part.
  Offset grab(WidgetTester tester) {
    final r = tester.getRect(sheetFinder);
    return Offset(r.left + 30, r.top + 40);
  }

  /// Rests the sheet on [stop] (0 middle, 1 full) with slow drags
  /// of [step] px each, released still.
  Future<void> goTo(WidgetTester tester, int stop, List<double> tops) async {
    for (var i = 0; i < stop; i++) {
      final from = grab(tester);
      final g = await tester.startGesture(from);
      final dy = tops[i + 1] - tops[i];
      for (var k = 1; k <= 10; k++) {
        await g.moveBy(Offset(0, dy / 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await frames(tester, 15);
    }
  }

  // Sheet tops at 402x874, insets 62/34: today's middle stop (was stop 2)
  // and full at y = 0. The old low stop (659.6) and stop 3 (309.5) are no
  // longer stops.
  const spec = <double>[548.3, 0];

  group('402x874 insets 62/34', () {
    testWidgets('two stops at the spec heights', (tester) async {
      await pumpHome(tester);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await goTo(tester, 1, spec);
      expect(sheetTop(tester), closeTo(spec[1], 1), reason: 'full');
      await done(tester);
    });

    for (final speed in [600.0, 2000.0, 6000.0]) {
      testWidgets('flick up at $speed px/s: full in one flick', (tester) async {
        await pumpHome(tester);
        await tester.flingFrom(grab(tester), const Offset(0, -80), speed);
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(spec[1], 1));
        await done(tester);
      });

      testWidgets('flick down from full at $speed px/s lands on the middle '
          'stop, never below', (tester) async {
        await pumpHome(tester);
        await goTo(tester, 1, spec);
        expect(sheetTop(tester), closeTo(spec[1], 1));
        await tester.flingFrom(grab(tester), const Offset(0, 80), speed);
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(spec[0], 1));
        await tester.flingFrom(grab(tester), const Offset(0, 80), speed);
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(spec[0], 1), reason: 'no lower');
        await done(tester);
      });
    }

    testWidgets('slow drag: under half way back, past half way full', (
      tester,
    ) async {
      await pumpHome(tester);
      await goTo(tester, 1, [spec[0], spec[0] - 30]);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await goTo(tester, 1, [spec[0], spec[0] * 0.4]);
      expect(sheetTop(tester), closeTo(spec[1], 1));
      await done(tester);
    });

    testWidgets('drag from middle to just under full, release still: full', (
      tester,
    ) async {
      await pumpHome(tester);
      await goTo(tester, 1, [spec[0], spec[1] + 10]);
      expect(sheetTop(tester), closeTo(spec[1], 1));
      await done(tester);
    });

    testWidgets('no auto-move at either stop (10 s)', (tester) async {
      await pumpHome(tester);
      for (var s = 0; s < 2; s++) {
        if (s > 0) await goTo(tester, 1, [sheetTop(tester), spec[s]]);
        final before = sheetTop(tester);
        expect(before, closeTo(spec[s], 1), reason: 'at $s');
        await frames(tester, 100);
        expect(sheetTop(tester), closeTo(before, 0.01), reason: 'stop $s');
      }
      await done(tester);
    });

    testWidgets('a finger down mid-glide catches the sheet; a still release '
        'goes by the half-way rule', (tester) async {
      await pumpHome(tester);
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      await tester.pump(const Duration(milliseconds: 40));
      final g = await tester.startGesture(grab(tester));
      await tester.pump(const Duration(milliseconds: 16));
      final caught = sheetTop(tester);
      await frames(tester, 3, ms: 50);
      expect(sheetTop(tester), closeTo(caught, 0.5), reason: 'held');
      // Drag on down past the middle and release still: middle.
      for (var k = 0; k < 10; k++) {
        await g.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await done(tester);
    });

    testWidgets('Home on the bar lowers the sheet to the middle stop; a tab '
        'round trip leaves it there', (tester) async {
      await pumpHome(tester);
      await goTo(tester, 1, spec);
      await tester.tap(homeTab);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await tester.tap(
        find.descendant(of: barFinder, matching: find.text('Account')),
      );
      await frames(tester, 15);
      await tester.tap(homeTab);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await done(tester);
    });

    testWidgets('the bar holds at both stops; a drag up from the bar goes '
        'to full', (tester) async {
      const want = Rect.fromLTRB(59.2, 775.3, 342.8, 831.4);
      await pumpHome(tester);
      for (var s = 0; s < 2; s++) {
        if (s > 0) await goTo(tester, 1, [sheetTop(tester), spec[s]]);
        final r = tester.getRect(barFinder);
        expect(r.top, closeTo(want.top, 0.06), reason: 'stop $s');
        expect(r.left, closeTo(want.left, 0.06), reason: 'stop $s');
        expect(r.bottom, closeTo(want.bottom, 0.06), reason: 'stop $s');
      }
      await tester.tap(homeTab);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[0], 1), reason: "Home lowered");
      await tester.flingFrom(
        tester.getCenter(
          find.descendant(of: barFinder, matching: find.text('Payment')),
        ),
        const Offset(0, -300),
        3000,
      );
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[1], 1));
      await done(tester);
    });

    testWidgets('one light tick per landing, none at launch', (tester) async {
      await pumpHome(tester);
      await frames(tester, 10);
      expect(haptics, 0, reason: 'launch');
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      await frames(tester, 30);
      expect(haptics, 1);
      await tester.flingFrom(grab(tester), const Offset(0, 80), 2000);
      await frames(tester, 30);
      expect(haptics, 2);
      await done(tester);
    });

    testWidgets('a tap on the grab line goes to full; at full nothing', (
      tester,
    ) async {
      await pumpHome(tester);
      await tester.tap(handle.first);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(spec[1], 1));
      if (handle.evaluate().isNotEmpty &&
          tester.getRect(handle.first).height > 0) {
        await tester.tap(handle.first, warnIfMissed: false);
        await frames(tester, 15);
      }
      expect(sheetTop(tester), closeTo(spec[1], 1), reason: 'full stays');
      expect(whereTo, findsWidgets);
      await done(tester);
    });
  });

  group('Fable on step 1 (2 stops)', () {
    testWidgets('back at full lowers the sheet to the middle stop and does '
        'not leave the app', (tester) async {
      await pumpHome(tester);
      await goTo(tester, 1, spec);
      expect(sheetTop(tester), closeTo(spec[1], 1));
      await tester.binding.handlePopRoute();
      await frames(tester, 20);
      expect(appPops, 0, reason: 'the app stays');
      expect(find.byType(Home), findsOneWidget);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await done(tester);
    });

    testWidgets('the middle stop does not move when full moves', (
      tester,
    ) async {
      Home.debugFullSheetPixels = 600;
      addTearDown(() => Home.debugFullSheetPixels = null);
      await pumpHome(tester);
      expect(sheetTop(tester), closeTo(spec[0], 1));
      await done(tester);
    });

    testWidgets('a move lands within 340 ms of release, both ways', (
      tester,
    ) async {
      await pumpHome(tester);
      final times = <String>[];
      Future<void> move(int from, int to) async {
        final dir = to > from ? -1.0 : 1.0;
        await tester.flingFrom(grab(tester), Offset(0, dir * 50), 2000);
        var ms = 0;
        while ((sheetTop(tester) - spec[to]).abs() > 0.5 && ms < 3000) {
          await tester.pump(const Duration(milliseconds: 4));
          ms += 4;
        }
        times.add(
          '${from + 1}->${to + 1}: $ms ms (top ${sheetTop(tester).toStringAsFixed(2)})',
        );
        expect(ms, lessThanOrEqualTo(340), reason: times.join(', '));
        await frames(tester, 10);
      }

      for (final (a, b) in [(0, 1), (1, 0)]) {
        await move(a, b);
      }
      // ignore: avoid_print
      print('LANDING ${times.join(', ')}');
      await done(tester);
    });
  });

  testWidgets('390x844 insets 47/34: two stops, full at 0', (tester) async {
    await pumpHome(tester, size: const Size(390, 844), top: 47);
    final tops = <double>[sheetTop(tester)];
    await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
    await frames(tester, 15);
    tops.add(sheetTop(tester));
    expect(tops[0] > tops[1], isTrue, reason: '$tops');
    expect(tops[1], closeTo(0, 0.5), reason: '$tops');
    await done(tester);
  });
}
