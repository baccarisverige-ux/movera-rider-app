import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_glass_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-11-02: "When open sheet the glass disappear!" and "dont make
/// green color! Keep all black". With the Home sheet pulled fully up the
/// selected tab keeps the same glass bubble, inside the bar and the screen,
/// and its icon and label stay black.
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

  // LENS-BAR (owner 2026-12-13): at rest the selection is the flat grey
  // bubble (the lens shows only under a finger).
  final lens = find.byKey(const ValueKey('home-bar-bubble'));
  final surface = find.byKey(const ValueKey('home-sheet-surface'));
  final barSurface = find.byKey(const ValueKey('home-tab-bar-surface'));

  /// What lies behind the glass is seen, never tapped: no tap inside the bar
  /// reaches the sheet's page. (Before the new design: the page ended above
  /// the bar.)
  void expectNothingTappedBehind(WidgetTester tester) {
    final bar = tester.getRect(barSurface);
    final page = tester.renderObject(
      find.byKey(const ValueKey('home-sheet-content-clip')),
    );
    for (final x in [bar.left + 8, bar.center.dx, bar.right - 8]) {
      for (final y in [bar.top + 4, bar.center.dy, bar.bottom - 4]) {
        final behind = <RenderObject>[];
        void visit(RenderObject o) {
          behind.add(o);
          o.visitChildren(visit);
        }

        page.visitChildren(visit);
        final hits = tester
            .hitTestOnBinding(Offset(x, y))
            .path
            .map((e) => e.target)
            .toSet();
        expect(
          behind.whereType<RenderSemanticsGestureHandler>().any(hits.contains),
          isFalse,
          reason: 'a tap at $x, $y',
        );
      }
    }
  }

  Future<void> expectGlass(WidgetTester tester, {required bool open}) async {
    expect(lens, findsOneWidget);
    for (final fade in tester.widgetList<Opacity>(
      find.ancestor(of: lens, matching: find.byType(Opacity)),
    )) {
      expect(fade.opacity, 1, reason: 'the bubble is painted');
    }
    final rect = tester.getRect(lens);
    expect(rect.width, greaterThan(40));
    expect(rect.height, greaterThan(40));
    // On screen, not hanging past the bottom.
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(844));
    // Within the bar row, and nothing between it and the screen clips it.
    final row = tester.getRect(find.byType(HomeGlassBar));
    expect(rect.bottom, lessThanOrEqualTo(row.bottom + 2.01));
    RenderObject? r = tester.renderObject(lens).parent;
    while (r != null) {
      if (r is RenderClipRect || r is RenderClipRRect || r is RenderClipPath) {
        final box = r as RenderBox;
        final clip = box.localToGlobal(Offset.zero) & box.size;
        expect(
          clip.intersect(rect),
          rect,
          reason: '${r.runtimeType} cuts the lens',
        );
      }
      r = r.parent;
    }
    // Same glass as with the sheet down.
    final glass = tester.widget<DecoratedBox>(
      find.descendant(of: lens, matching: find.byType(DecoratedBox)),
    );
    expect((glass.decoration as BoxDecoration).color, HomeGlassBar.bubble);
    // The chosen tab's label is the blue word's colour, the same with the sheet
    // open or down.
    final label = tester.widget<Text>(
      find.descendant(of: barSurface, matching: find.text('Home')),
    );
    expect(
      label.style?.color,
      HomeDesign.blueWord,
      reason: open ? 'not teal with the sheet open' : 'blue with it down',
    );
  }

  for (final inset in [0.0, 34.0]) {
    testWidgets('the glass stays on the selected tab with the sheet open '
        '(bottom inset $inset)', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(bottom: inset);
      tester.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(tester.view.reset);
      try {
        await tester.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(kGlassAlways, isTrue);
        final downTop = tester.getRect(surface).top;
        // APPLEBAR 1.3: the down stop (whole Plan ahead card) never rises
        // above 65 % of the screen.
        expect(
          downTop,
          greaterThanOrEqualTo(844 * 0.35 - 0.5),
          reason: 'sheet starts down',
        );
        await expectGlass(tester, open: false);
        final barDown = tester.getRect(barSurface);
        expectNothingTappedBehind(tester);

        // Pull the sheet from its handle to the top: home sheet v3e step 1,
        // one stop per drag; 2 stops since APPLEBAR 1.3, so one pull.
        for (var pull = 0; pull < 1; pull++) {
          final handle =
              tester.getRect(surface).topCenter + const Offset(0, 20);
          await tester.timedDragFrom(
            handle,
            Offset(0, -handle.dy),
            const Duration(milliseconds: 500),
          );
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        expect(
          tester.getRect(surface).top,
          lessThan(60),
          reason: 'the sheet really is fully open',
        );
        await expectGlass(tester, open: true);
        // Owner 2026-12-03: the bar stays the floating frosted pill around
        // all icons with the sheet up: same rounded ends and side gaps.
        final barUp = tester.getRect(barSurface);
        expectNothingTappedBehind(tester);
        expect(barUp.left, closeTo(barDown.left, 0.5));
        expect(barUp.width, closeTo(barDown.width, 0.5));
        expect(barUp.height, closeTo(barDown.height, 0.5));
        expect(barUp.top, closeTo(barDown.top, 0.5));
        expect(barUp.left, greaterThan(20), reason: 'side gap kept');
        expect(
          find.descendant(of: find.byType(HomeGlassBar), matching: barSurface),
          findsOneWidget,
          reason: 'the capsule (ends rounded at half its height)',
        );
        expect(find.byType(Divider), findsNothing);
        expect(
          find.descendant(
            of: barSurface,
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
          reason: 'the page behind the glass is blurred, by one filter',
        );
        // Owner "Yes, move it up": the docked bar sits above the bottom
        // safe area and the lower half of every tab takes the tap.
        final row = tester.getRect(find.byType(HomeGlassBar));
        expect(row.bottom, lessThanOrEqualTo(844 - inset + 0.01));
        final items = find.descendant(
          of: barSurface,
          matching: find.byType(MoveraHitArea),
        );
        expect(items, findsNWidgets(4));
        for (var i = 0; i < 4; i++) {
          final item = items.at(i);
          final r = tester.getRect(item);
          final point = Offset(r.center.dx, r.top + r.height * 0.8);
          expect(point.dy, lessThan(844 - inset));
          final target = tester.renderObject(item);
          final hits = tester.hitTestOnBinding(point).path.map((e) => e.target);
          expect(
            hits.contains(target),
            isTrue,
            reason: 'tab $i lower half is tappable',
          );
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
