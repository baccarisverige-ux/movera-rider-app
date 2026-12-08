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
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// APPLEBAR (owner: keep the first bar 4be92469, adjust only the sheet):
/// with Apple's bar (83 pt, pinned to the old bottom line) the Home sheet
/// at every stop, and the Payment/Account pages, end 2 pt above the bar's
/// top: nothing behind the bar, no gap. Today's bar keeps main's numbers.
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
  tearDown(() => NativeGlassTabBar.debugSupported = null);

  Future<void> scale(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(builder: (_, __) => const SizedBox()),
    );
  }

  for (final (size, inset) in const [
    (Size(402, 874), 34.0),
    (Size(375, 667), 0.0),
  ]) {
    testWidgets('one height: content end and the low/middle rise follow '
        'Apple\'s bar at $size (today\'s bar unchanged)', (t) async {
      await scale(t, size);
      NativeGlassTabBar.debugSupported = false;
      final endOld = HomeSheetScroll.contentEndFromBottom(inset);
      final riseOld = HomeSheetScroll.barRise(inset);
      expect(
        endOld,
        closeTo(
          HomeSheetScroll.barGap(inset) +
              ResSize.h * (HomeSheetScroll.barVisible + 2),
          1e-9,
        ),
      );
      NativeGlassTabBar.debugSupported = true;
      final end = HomeSheetScroll.contentEndFromBottom(inset);
      expect(
        end,
        closeTo(
          HomeSheetScroll.barGap(inset) +
              HomeSheetScroll.appleBarHeight +
              HomeSheetScroll.appleBarClear,
          1e-9,
        ),
      );
      final grow =
          HomeSheetScroll.appleBarHeight +
          HomeSheetScroll.appleBarClear -
          ResSize.h * (HomeSheetScroll.barVisible + 2);
      expect(HomeSheetScroll.barRise(inset) - riseOld, closeTo(grow, 1e-9));
      // ignore: avoid_print
      print(
        'APPLEBAR sheet room $size: content end from bottom '
        '${endOld.toStringAsFixed(2)} -> ${end.toStringAsFixed(2)}; '
        'bar top from bottom '
        '${(HomeSheetScroll.barGap(inset) + ResSize.h * HomeSheetScroll.barVisible).toStringAsFixed(2)} -> '
        '${(HomeSheetScroll.barGap(inset) + HomeSheetScroll.appleBarHeight).toStringAsFixed(2)}; '
        'low/middle rise +${grow.toStringAsFixed(2)}',
      );
    });

    testWidgets('Home sheet down, middle, full end above Apple\'s bar top at '
        '$size, no gap', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(t.view.reset);
      NativeGlassTabBar.debugSupported = true;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final barTop =
            size.height -
            HomeSheetScroll.barGap(inset) -
            HomeSheetScroll.appleBarHeight;
        for (final stop in ['down', 'middle', 'full']) {
          final clip = t.renderObject<RenderClipRect>(
            find.byKey(const ValueKey('home-sheet-content-clip')),
          );
          final end = clip
              .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
              .dy;
          // Owner: a clear 12 pt between the bar top and the content.
          expect(end, closeTo(barTop - 12, 0.01), reason: stop);
          if (stop == 'down') {
            final card = t.getRect(find.byKey(const ValueKey('home-where-to')));
            expect(barTop - card.bottom, greaterThanOrEqualTo(12 - 0.01));
            // ignore: avoid_print
            print(
              'APPLEBAR $size down: Where to? bottom '
              '${card.bottom.toStringAsFixed(2)}, bar top '
              '${barTop.toStringAsFixed(2)}, gap '
              '${(barTop - card.bottom).toStringAsFixed(2)}',
            );
          }
          await t.tap(find.bySemanticsLabel('Toggle home panel').first);
          for (var i = 0; i < 15; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        );
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('C5 v2: every icon is a template (Account too); selected '
      'systemBlue, others today\'s grey', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.debugSupported = true;
    await t.pumpWidget(
      MaterialApp(
        home: NativeGlassTabBar(
          fallback: const SizedBox(),
          selectedIndex: 0,
          entries: [
            for (final (a, tint) in [
              ('assets/icons/solar_home.svg', true),
              ('assets/icons/nav_account_blue.svg', false),
            ])
              LiquidGlassNavEntry(
                iconAsset: a,
                label: a,
                tintIcon: tint,
                onTap: () {},
              ),
          ],
        ),
      ),
    );
    for (var i = 0; i < 20 && find.byType(UiKitView).evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    final p =
        t.widget<UiKitView>(find.byType(UiKitView)).creationParams
            as Map<String, Object?>;
    expect(p['template'], [true, true]);
    expect(p['selectedInk'], 0xFF007AFF);
    expect(p['unselectedInk'], NativeGlassTabBar.unselectedInk.toARGB32());
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
}
