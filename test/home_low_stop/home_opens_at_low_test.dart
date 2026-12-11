// Owner 2026-12-10 ("make the home page sheet like down by default"): Home
// opens with its sheet at the LOW stop; dragging is unchanged.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // The app's default (test/flutter_test_config.dart turns it off for the
    // tests written for the down stop).
    Home.opensAtLow = true;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    AppScope.instance.promotion.value = null;
    Home.opensAtLow = false;
  });

  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final whereCard = find.descendant(
    of: sheet,
    matching: find.byType(WhereToCard),
  );
  const size = Size(402, 874);
  const bottom = 34.0;

  Future<void> pumpHome(WidgetTester t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: bottom);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: bottom);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  }

  double barTop() => size.height - HomeSheetScroll.barTopFromBottom(bottom);

  test('the app opens Home at LOW by default', () {
    expect(Home.opensAtLowDefault, isTrue);
  });

  // Owner TestFlight 2026-12-10: Home showed at MIDDLE first, then slid to
  // LOW. The first frame Home is painted is already at LOW, and no painted
  // frame shows the sheet anywhere else.
  testWidgets('the first painted frame is at LOW; no frame shows MIDDLE', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: bottom);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: bottom);
    addTearDown(t.view.reset);
    final shown = find.byKey(const ValueKey('home-until-low'));
    final frames = <({int ms, double opacity, double top, double where})>[];
    void record(int ms) {
      // Before the sheet is built nothing of it is painted.
      if (shown.evaluate().isEmpty || whereCard.evaluate().isEmpty) {
        frames.add((ms: ms, opacity: 0, top: double.infinity, where: 0));
        return;
      }
      frames.add((
        ms: ms,
        opacity: t.widget<Opacity>(shown).opacity,
        top: t.getRect(sheet).top,
        where: t.getRect(whereCard).bottom,
      ));
    }

    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    record(0);
    for (var ms = 16; ms <= 2000; ms += 16) {
      await t.pump(const Duration(milliseconds: 16));
      record(ms);
    }
    expect(frames.first.opacity, 0, reason: 'nothing painted before LOW');
    final painted = frames.where((f) => f.opacity > 0).toList();
    expect(painted, isNotEmpty);
    final lowTop = frames.last.top;
    expect(frames.last.where, closeTo(barTop() - 12, 0.6), reason: 'LOW');
    for (final f in painted) {
      expect(f.opacity, 1, reason: 'no fade at ${f.ms} ms');
      expect(f.top, closeTo(lowTop, 0.5), reason: 'at LOW at ${f.ms} ms');
    }
    // The sheet did stand higher (MIDDLE) while unpainted.
    expect(
      frames.where((f) => f.opacity == 0).any((f) => f.top < lowTop - 20),
      isTrue,
    );
    // Shown as soon as LOW is reached, not by the safety timeout.
    expect(painted.first.ms, lessThan(Home.lowRevealTimeout.inMilliseconds));
    await unmount(t);
  });

  testWidgets('Home opens at LOW: "Where to?" sits 12 pt above the bar', (
    t,
  ) async {
    await pumpHome(t);
    expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
    final lowTop = t.getRect(sheet).top;
    // Dragging up works as before: one fling up leaves LOW for a higher stop.
    final r = t.getRect(sheet);
    await t.flingFrom(
      Offset(r.left + 30, r.top + 12),
      const Offset(0, -80),
      2000,
    );
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getRect(sheet).top, lessThan(lowTop - 50));
    await unmount(t);
  });

  // Owner 2026-12-10: LOW -> MIDDLE moves the map with the sheet, frame by
  // frame (like MIDDLE -> full), and the camera never moves after the stop.
  testWidgets('dragging up from LOW: the map moves during the drag, with the '
      'sheet; the camera padding never changes', (t) async {
    await pumpHome(t);
    // The map slot: the live map, or (no location fix in this test) the
    // locating surface in its place; both move the same way.
    final live = find.byKey(const ValueKey('home-map-layer'));
    final map = live.evaluate().isNotEmpty
        ? live
        : find.byKey(const ValueKey('home-map-locating'));
    EdgeInsets? padding() => live.evaluate().isEmpty
        ? null
        : (t.widget(live) as dynamic).padding as EdgeInsets;
    final pad = padding();
    final startMap = t.getRect(map).top;
    final startSheet = t.getRect(sheet).top;
    final g = await t.startGesture(
      Offset(t.getRect(sheet).left + 30, t.getRect(sheet).top + 12),
    );
    final mapTops = <double>[];
    final sheetTops = <double>[];
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(0, -20));
      await t.pump(const Duration(milliseconds: 16));
      mapTops.add(t.getRect(map).top);
      sheetTops.add(t.getRect(sheet).top);
      expect(padding(), pad, reason: 'no camera move during the drag');
    }
    // While the finger is still down the map has already moved, step by
    // step, a third as far as the sheet.
    for (var i = 1; i < mapTops.length; i++) {
      expect(mapTops[i], lessThan(mapTops[i - 1]), reason: 'step $i');
    }
    final sheetMoved = startSheet - sheetTops.last;
    final mapMoved = startMap - mapTops.last;
    expect(sheetMoved, greaterThan(100));
    expect(mapMoved, closeTo(sheetMoved / 3, 2));
    await g.up();
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
      expect(padding(), pad, reason: 'no camera move after the stop');
    }
    await unmount(t);
  });

  testWidgets('off: Home opens at the down stop, as before', (t) async {
    Home.opensAtLow = false;
    await pumpHome(t);
    expect(t.getRect(whereCard).bottom, lessThan(barTop() - 60));
    await unmount(t);
  });
}
