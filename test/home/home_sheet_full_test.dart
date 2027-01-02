import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_place_tabs.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rider_look/look_harness.dart' show homeSheetTopBlueAt, isPaint;

/// Home sheet v3e, step 3 (owner-approved 2026-12-04, "it becomes FULL
/// SCREEN"): at full the sheet is one plain white screen from y = 0, the
/// menu + places capsule stays where it is above it, and "Where to?" starts
/// 18 pt below the capsule.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // No promotion row left from an earlier test (it would sit above
    // Where to? at the down stop and move the down stop).
    AppScope.instance.promotion.value = null;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });

  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));
  final cardFinder = find.byType(WhereToCard);
  final capsuleFinder = find.byKey(const ValueKey('home-top-capsule'));
  final actionsFinder = find.byType(PremiumTopActions);
  final barFinder = find.byKey(const ValueKey('home-tab-bar-surface'));
  final handle = find.byTooltip('Toggle home panel');
  final shot = GlobalKey();

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  var appPops = 0;

  Future<void> pumpHome(
    WidgetTester tester,
    Size size,
    double top,
    double bottom,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    appPops = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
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
      RepaintBoundary(
        key: shot,
        child: MoveraScreenUtilInit(
          builder: (_, __) =>
              MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
        ),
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

  Future<void> up(WidgetTester tester) async {
    final r = tester.getRect(sheetFinder);
    await tester.flingFrom(
      Offset(r.left + 30, r.top + 40),
      const Offset(0, -80),
      2000,
    );
    await frames(tester, 15);
  }

  BoxDecoration surface(WidgetTester tester) =>
      tester.widget<Container>(sheetFinder).decoration! as BoxDecoration;

  double shadowAlpha(WidgetTester tester) {
    final s = surface(tester).boxShadow;
    return s == null || s.isEmpty ? 0 : s.first.color.a;
  }

  double handleOpacity(WidgetTester tester) {
    final o = find.ancestor(of: handle, matching: find.byType(Opacity));
    if (o.evaluate().isEmpty) return 1;
    return tester.widget<Opacity>(o.first).opacity;
  }

  void expectCardClear(
    WidgetTester tester,
    Rect capsule,
    double inset,
    String at,
  ) {
    final card = tester.getRect(cardFinder);
    expect(card.top, greaterThanOrEqualTo(capsule.bottom - 0.01), reason: at);
    expect(card.top, greaterThanOrEqualTo(inset), reason: at);
  }

  const phones = <(Size, double, double, Rect)>[
    (Size(402, 874), 62, 34, Rect.fromLTRB(285.78, 53.8, 385.74, 99.8)),
    (Size(390, 844), 47, 34, Rect.fromLTRB(274.26, 52.0, 374.22, 98.0)),
    (Size(375, 667), 20, 0, Rect.fromLTRB(259.87, 42.5, 359.83, 88.5)),
  ];

  void expectRect(Rect a, Rect w, String at) {
    expect(a.left, closeTo(w.left, 0.06), reason: at);
    expect(a.top, closeTo(w.top, 0.06), reason: at);
    expect(a.right, closeTo(w.right, 0.06), reason: at);
    expect(a.bottom, closeTo(w.bottom, 0.06), reason: at);
  }

  for (final (size, top, bottom, capsule) in phones) {
    testWidgets('$size: full is one plain screen from y = 0; the '
        'capsule stays; the top row beside it, Where to? below', (
      tester,
    ) async {
      await pumpHome(tester, size, top, bottom);
      final tops = <double>[sheetTop(tester)];
      expectRect(tester.getRect(capsuleFinder), capsule, 'stop 1');
      expectCardClear(tester, capsule, top, 'stop 1');
      // APPLEBAR 1.3 (2 stops): from the down stop to full, every frame
      // of the drag and the glide.
      expect(tops[0], greaterThan(200));
      final r = tester.getRect(sheetFinder);
      final g = await tester.startGesture(Offset(r.left + 30, r.top + 40));
      final alphas = <double>[shadowAlpha(tester)];
      final opacities = <double>[handleOpacity(tester)];
      // 85 % of the way: the finger never runs past full into the content
      // (the content-drag hand-over is step 4).
      final step = -r.top * 0.85 / 30;
      for (var k = 0; k < 30; k++) {
        await g.moveBy(Offset(0, step));
        await tester.pump(const Duration(milliseconds: 16));
        expectRect(tester.getRect(capsuleFinder), capsule, 'drag $k');
        expectCardClear(tester, capsule, top, 'drag $k');
        alphas.add(shadowAlpha(tester));
        opacities.add(handleOpacity(tester));
      }
      await g.up();
      for (var k = 0; k < 40; k++) {
        await tester.pump(const Duration(milliseconds: 16));
        expectRect(tester.getRect(capsuleFinder), capsule, 'glide $k');
        expectCardClear(tester, capsule, top, 'glide $k');
        alphas.add(shadowAlpha(tester));
        opacities.add(handleOpacity(tester));
      }
      await frames(tester, 10);
      expect(sheetTop(tester), closeTo(0, 0.01), reason: 'full at y = 0');
      // Smooth: never rises again, no jump over a quarter in one frame.
      for (final (name, list, full) in [
        ('shadow', alphas, alphas.first),
        ('grab line', opacities, 1.0),
      ]) {
        for (var i = 1; i < list.length; i++) {
          expect(list[i], lessThanOrEqualTo(list[i - 1] + 1e-6), reason: name);
          expect(list[i - 1] - list[i], lessThan(full * 0.25), reason: name);
        }
        expect(list.last, 0, reason: '$name at full');
      }
      // Plain: no grab line painted or tappable, no chevron on the sheet.
      expect(surface(tester).boxShadow == null, isTrue);
      expect(handleOpacity(tester), 0);
      for (final icon in [
        Icons.keyboard_arrow_down,
        Icons.keyboard_arrow_down_rounded,
        Icons.expand_more,
        Icons.expand_more_rounded,
      ]) {
        expect(
          find.descendant(of: sheetFinder, matching: find.byIcon(icon)),
          findsNothing,
        );
      }
      // The new design: the top row stands beside the capsule, never under
      // it, and Where to? 10 of 402 pt under the row.
      final row = tester.getRect(find.byType(HomePlaceTabs));
      final cap = tester.getRect(capsuleFinder);
      expect(row.right, lessThanOrEqualTo(cap.left + 0.01));
      expect(row.center.dy, closeTo(cap.center.dy, 12));
      expect(
        tester.getRect(cardFinder).top,
        closeTo(row.bottom + 10 * size.width / 402, 0.5),
      );
      expect(surface(tester).borderRadius, isNull);
      // Owner 2026-12-24: the sheet's light blue behind the status bar.
      final boundary =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage();
        return image.toByteData(format: ui.ImageByteFormat.rawRgba);
      });
      final w = size.width.round();
      for (final p in [
        const Offset(20, 0),
        const Offset(20, 5),
        Offset(size.width / 2, top / 2),
      ]) {
        final i = (p.dy.round() * w + p.dx.round()) * 4;
        expect(
          Color.fromARGB(
            255,
            bytes!.getUint8(i),
            bytes.getUint8(i + 1),
            bytes.getUint8(i + 2),
          ),
          isPaint(homeSheetTopBlueAt(p.dy.roundToDouble())),
          reason: 'the blue at $p',
        );
      }
      // The page runs on behind the glass bar, but a tap on the bar reaches
      // nothing of the page.
      final bar = tester.getRect(barFinder);
      final page = tester.renderObject(
        find.byKey(const ValueKey('home-sheet-content-clip')),
      );
      expect(
        tester
            .hitTestOnBinding(bar.center)
            .path
            .map((e) => e.target)
            .whereType<RenderObject>()
            .any((o) {
              for (RenderObject? up = o; up != null; up = up.parent) {
                if (up == page) return true;
              }
              return false;
            }),
        isFalse,
      );
      // The capsule is painted above the sheet and its buttons work.
      final hit = tester
          .hitTestOnBinding(
            tester.getCenter(find.byKey(const ValueKey('home-menu'))),
          )
          .path
          .map((e) => e.target)
          .toList();
      expect(hit.first, isNot(tester.renderObject(sheetFinder)));
      expect(
        hit.any(
          (t) =>
              t is RenderObject &&
              find
                  .descendant(
                    of: actionsFinder,
                    matching: find.byWidgetPredicate((_) => true),
                  )
                  .evaluate()
                  .any((e) => e.renderObject == t),
        ),
        isTrue,
        reason: 'the menu button is hit at full',
      );
      await done(tester);
    });
  }

  Future<void> toFull(WidgetTester tester) async {
    await up(tester);
    expect(sheetTop(tester), closeTo(0, 0.01));
  }

  const p402 = Size(402, 874);

  testWidgets('menu and places buttons work at full', (tester) async {
    await pumpHome(tester, p402, 62, 34);
    await toFull(tester);
    await tester.tap(find.byKey(const ValueKey('home-places')));
    await frames(tester, 5);
    expect(find.byKey(const ValueKey('home-places-up')), findsOneWidget);
    await done(tester);
  });

  testWidgets('status bar icons are dark at full and on the way', (
    tester,
  ) async {
    await pumpHome(tester, p402, 62, 34);
    await toFull(tester);
    final regions = tester
        .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        )
        .toList();
    expect(regions, isNotEmpty);
    final style = regions.first.value;
    expect(style.statusBarIconBrightness, Brightness.dark);
    expect(style.statusBarBrightness, Brightness.light);
    await done(tester);
  });

  testWidgets('down from full: a flick lands on the down stop; back and '
      'Home go to the down stop', (tester) async {
    await pumpHome(tester, p402, 62, 34);
    final low = sheetTop(tester);
    await up(tester);
    await tester.flingFrom(const Offset(100, 400), const Offset(0, 80), 2000);
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(low, 0.5));
    await up(tester);
    await tester.binding.handlePopRoute();
    await frames(tester, 15);
    expect(appPops, 0);
    expect(sheetTop(tester), closeTo(low, 0.5));
    await toFull(tester);
    await tester.tap(
      find.descendant(of: barFinder, matching: find.text('Home')),
    );
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(low, 0.5));
    await done(tester);
  });

  testWidgets('a screen reader can still lower the sheet at full', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(tester, p402, 62, 34);
    final stop3 = sheetTop(tester);
    await up(tester);
    final node = tester.getSemantics(
      find.bySemanticsLabel('Toggle home panel').first,
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        nodeId: node.id,
        viewId: tester.view.viewId,
      ),
    );
    await frames(tester, 15);
    expect(sheetTop(tester), closeTo(stop3, 0.5));
    semantics.dispose();
    await done(tester);
  });

  testWidgets('under Payment the capsule is not shown or tappable', (
    tester,
  ) async {
    await pumpHome(tester, p402, 62, 34);
    await tester.tap(
      find.descendant(of: barFinder, matching: find.text('Payment')),
    );
    await frames(tester, 15);
    expect(capsuleFinder, findsNothing);
    final at = const Offset(340, 75);
    final hits = tester.hitTestOnBinding(at).path.map((e) => e.target);
    expect(
      hits.whereType<RenderObject>().any(
        (r) => r.debugCreator.toString().contains('PremiumTopActions'),
      ),
      isFalse,
    );
    await done(tester);
  });

  // The same spring; the way is a quarter longer in the new design.
  testWidgets('down <-> full lands within 340 ms', (tester) async {
    await pumpHome(tester, p402, 62, 34);
    final stop3 = sheetTop(tester);
    final times = <int>[];
    for (final (dir, target) in [(-1.0, 0.0), (1.0, stop3)]) {
      final r = tester.getRect(sheetFinder);
      await tester.flingFrom(
        Offset(r.left + 30, r.top + 40 + (dir > 0 ? 300 : 0)),
        Offset(0, dir * 50),
        2000,
      );
      var ms = 0;
      while ((sheetTop(tester) - target).abs() > 0.5 && ms < 3000) {
        await tester.pump(const Duration(milliseconds: 4));
        ms += 4;
      }
      times.add(ms);
      await frames(tester, 10);
    }
    // ignore: avoid_print
    print('LANDING down->full ${times[0]} ms, full->down ${times[1]} ms');
    expect(times.every((t) => t <= 340), isTrue, reason: '$times');
    await done(tester);
  });

  test('scroll padding helper still in place', () {
    expect(HomeSheetScroll.fade, 16);
  });
}
