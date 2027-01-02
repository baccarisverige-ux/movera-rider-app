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
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

/// Home sheet v3e, step 1 (owner-approved 2026-12-04, motion), rewritten for
/// APPLEBAR 1.3 (owner 2026-12-08, "Only 2 stops") and measured for the new
/// rider design (2027-01-02): the down stop (top row, Where to? and the
/// address card) and full. Flick up from down =
/// full; flick down from full = down; a still release in between = the
/// nearest stop; Back from full = down. No auto-move; the grab line moves up
/// one stop. The tab bar never moves.
void main() {
  // This file starts with the Recent flag off; the groups below set it.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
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

  // A point on the sheet to grab: the Where to? bar, or the sheet's top
  // edge region when the bar is off the sheet's visible part.
  Offset grab(WidgetTester tester) {
    final r = tester.getRect(sheetFinder);
    return Offset(r.left + 30, r.top + 40);
  }

  /// Rests the sheet on [stop] (0 down, 1 full) with slow one-stop drags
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

  // 402x874 insets 62/34: the down stop's top comes from its content, the
  // address card's edge 35 above the bar (761). With the chosen place and two
  // recents it is 400, as in the approved picture; the place alone is 116.7
  // lower. Full is at y = 0. Before the new design: 336.8 for all three.
  for (final (recentOn, count, spec) in const [
    (false, 0, <double>[516.7, 0]),
    (true, 0, <double>[516.7, 0]),
    (true, 3, <double>[400, 0]),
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

      group('402x874 insets 62/34', () {
        testWidgets('two stops at the spec heights', (tester) async {
          await pumpHome(tester);
          expect(sheetTop(tester), closeTo(spec[0], 1));
          expect(
            find.byKey(const ValueKey('home-recent-1'), skipOffstage: false),
            recentOn && count == 3 ? findsOneWidget : findsNothing,
          );
          for (var s = 1; s < 2; s++) {
            await goTo(tester, 1, [sheetTop(tester), spec[s]]);
            expect(sheetTop(tester), closeTo(spec[s], 1), reason: 'stop $s');
          }
          await done(tester);
        });

        for (final speed in [600.0, 2000.0, 6000.0]) {
          testWidgets('flick up at $speed px/s from down: full', (
            tester,
          ) async {
            await pumpHome(tester);
            for (var s = 1; s < 2; s++) {
              await tester.flingFrom(grab(tester), const Offset(0, -80), speed);
              await frames(tester, 15);
              expect(sheetTop(tester), closeTo(spec[s], 1), reason: 'to $s');
            }
            await done(tester);
          });

          testWidgets('flick down from full at $speed px/s lands on down', (
            tester,
          ) async {
            await pumpHome(tester);
            await goTo(tester, 1, spec);
            expect(sheetTop(tester), closeTo(spec[1], 1));
            for (var s = 0; s >= 0; s--) {
              await tester.flingFrom(grab(tester), const Offset(0, 80), speed);
              await frames(tester, 15);
              expect(sheetTop(tester), closeTo(spec[s], 1), reason: 'to $s');
            }
            await done(tester);
          });
        }

        testWidgets('slow drag, released still: the nearest stop', (
          tester,
        ) async {
          await pumpHome(tester);
          // Down, dragged a little: back to down.
          await goTo(tester, 1, [spec[0], spec[0] - 30]);
          expect(sheetTop(tester), closeTo(spec[0], 1));
          // Down, dragged past the halfway point: full.
          await goTo(tester, 1, [spec[0], spec[0] * 0.4]);
          expect(sheetTop(tester), closeTo(spec[1], 1));
          await done(tester);
        });

        testWidgets('drag from full a little down, release still: full', (
          tester,
        ) async {
          await pumpHome(tester);
          await goTo(tester, 1, spec);
          await goTo(tester, 1, [spec[1], spec[1] + 40]);
          expect(sheetTop(tester), closeTo(spec[1], 1));
          await done(tester);
        });

        testWidgets('no auto-move at any stop (10 s)', (tester) async {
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

        testWidgets('a finger down mid-glide catches the sheet; release keeps '
            'the one-stop rule from where it started', (tester) async {
          await pumpHome(tester);
          await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
          await tester.pump(const Duration(milliseconds: 40));
          final g = await tester.startGesture(grab(tester));
          await tester.pump(const Duration(milliseconds: 16));
          final caught = sheetTop(tester);
          await frames(tester, 3, ms: 50);
          expect(sheetTop(tester), closeTo(caught, 0.5), reason: 'held');
          // Drag back down near the down stop and release still: the nearest
          // stop, down.
          for (var k = 0; k < 10; k++) {
            await g.moveBy(Offset(0, (spec[0] - caught + 20) / 10));
            await tester.pump(const Duration(milliseconds: 16));
          }
          await tester.pump(const Duration(milliseconds: 300));
          await g.up();
          await frames(tester, 15);
          expect(sheetTop(tester), closeTo(spec[0], 1));
          await done(tester);
        });

        testWidgets('Home on the bar lowers the sheet; a tab round trip '
            'leaves it low', (tester) async {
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

        testWidgets('the bar holds at both stops; a drag up from the bar '
            'moves one stop', (tester) async {
          const want = Rect.fromLTRB(53, 761, 349, 823);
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

        testWidgets('one light tick per landing, none at launch', (
          tester,
        ) async {
          await pumpHome(tester);
          await frames(tester, 10);
          expect(haptics, 0, reason: 'launch');
          // The spring's tail runs about 2 s at 100 ms frames.
          await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
          await frames(tester, 30);
          expect(haptics, 1);
          await tester.flingFrom(grab(tester), const Offset(0, 80), 2000);
          await frames(tester, 30);
          expect(haptics, 2);
          await done(tester);
        });

        testWidgets('a tap on the grab line moves up one stop; at full '
            'nothing', (tester) async {
          await pumpHome(tester);
          for (var s = 1; s < 2; s++) {
            await tester.tap(handle.first);
            await frames(tester, 15);
            expect(sheetTop(tester), closeTo(spec[s], 1), reason: 'to $s');
          }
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

      group('Fable on step 1', () {
        for (final stop in [1]) {
          testWidgets('back at full lowers the sheet to down and '
              'does not leave the app', (tester) async {
            await pumpHome(tester);
            await goTo(tester, stop, spec);
            expect(sheetTop(tester), closeTo(spec[stop], 1));
            await tester.binding.handlePopRoute();
            await frames(tester, 20);
            expect(appPops, 0, reason: 'the app stays');
            expect(find.byType(Home), findsOneWidget);
            expect(sheetTop(tester), closeTo(spec[0], 1));
            await done(tester);
          });
        }

        testWidgets('the down stop does not move when full moves', (
          tester,
        ) async {
          Home.debugFullSheetPixels = 700;
          addTearDown(() => Home.debugFullSheetPixels = null);
          await pumpHome(tester);
          expect(sheetTop(tester), closeTo(spec[0], 1));
          await done(tester);
        });

        testWidgets('a one-stop move lands within 300 ms of release, every '
            'stop pair', (tester) async {
          await pumpHome(tester);
          final times = <String>[];
          Future<void> move(int from, int to) async {
            final dir = to > from ? -1.0 : 1.0;
            // The fling and "landed" this was set for, on a way of 336.8,
            // both scaled to today's longer way (the spring is the same).
            final way = (spec[0] - spec[1]) / 336.8;
            await tester.flingFrom(
              grab(tester),
              Offset(0, dir * 50 * way),
              2000 * way,
            );
            var ms = 0;
            while ((sheetTop(tester) - spec[to]).abs() > 0.5 * way &&
                ms < 3000) {
              await tester.pump(const Duration(milliseconds: 4));
              ms += 4;
            }
            times.add(
              '${from + 1}->${to + 1}: $ms ms (top ${sheetTop(tester).toStringAsFixed(2)})',
            );
            expect(ms, lessThanOrEqualTo(300), reason: times.join(', '));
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
    });
  }

  testWidgets('390x844 insets 47/34: two stops, down then full at 0', (
    tester,
  ) async {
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
