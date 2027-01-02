import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The bottom bar's icons (owner 2026-12-26), chosen and not, on the real
/// Home: today's bar (older iPhones, Android and the web draw the same one)
/// and what Apple's bar is given.
const _names = ['Home', 'Payment', 'Activity', 'Account'];
const _plain = [
  AppAssets.tabHomeOutline,
  AppAssets.navCardOutline,
  AppAssets.tabClockArrowLine,
  AppAssets.tabPersonLine,
];
const _chosen = [
  AppAssets.tabHomeFilled,
  AppAssets.navCardFilled,
  AppAssets.tabClockArrowFilled,
  AppAssets.tabPersonFilled,
];

/// Our own bar's icons in the new rider design (2027-01-02).
const _glyphs = [
  HomeGlyph.tabHouse,
  HomeGlyph.tabCard,
  HomeGlyph.tabClock,
  HomeGlyph.tabPerson,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    CustomGoogleMap.debugMounted.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });
  tearDown(() {
    NativeGlassTabBar.debugSupported = null;
    LocationRepository.debugForgetSessionFix();
    CustomGoogleMap.debugMounted.clear();
  });

  Future<void> pumpHome(WidgetTester t, TargetPlatform platform) async {
    await t.runAsync(loadDeferredScreens);
    debugDefaultTargetPlatformOverride = platform;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('today\'s bar, ${platform.name}: only the chosen tab is '
        'blue; the others have the line icons\' own colour', (t) async {
      await pumpHome(t, platform);
      for (final chosen in [0, 1, 2, 3, 0]) {
        await t.tap(find.text(_names[chosen]).last);
        for (var i = 0; i < 50; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        for (var tab = 0; tab < 4; tab++) {
          final item = find.descendant(
            of: find.byKey(const ValueKey('home-tab-bar-surface')),
            matching: find.byWidgetPredicate(
              (w) => w is MoveraHitArea && w.label == _names[tab],
            ),
          );
          final icon = t.widget<HomeGlyphIcon>(
            find.descendant(of: item, matching: find.byType(HomeGlyphIcon)),
          );
          final reason = '${_names[tab]} with ${_names[chosen]} chosen';
          expect(icon.glyph, _glyphs[tab], reason: reason);
          expect(
            icon.color,
            tab == chosen ? HomeDesign.blue : HomeDesign.icon,
            reason: reason,
          );
        }
      }
      await done(t);
    });
  }

  testWidgets('Apple\'s bar is given the same drawings: the lines to be drawn '
      'in black, the rest in their own colours', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      // The view is never made: only what it would be given counts.
      (call) => call.method == 'create'
          ? Completer<Object?>().future
          : Future<Object?>.value(),
    );
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    await pumpHome(t, TargetPlatform.iOS);
    final view = find.descendant(
      of: find.byType(NativeGlassTabBar),
      matching: find.byType(UiKitView),
    );
    for (var i = 0; i < 40 && view.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    final given =
        t.widget<UiKitView>(view).creationParams! as Map<String, Object?>;
    expect(given['labels'], _names);
    expect(given['template'], [true, true, false, false]);
    expect(given['selectedTemplate'], [false, false, false, false]);
    expect(given['unselectedInk'], NativeGlassTabBar.tabBlack.toARGB32());
    expect(given['selectedInk'], NativeGlassTabBar.tabBlue.toARGB32());
    final drawn = await t.runAsync(
      () async => [
        for (final assets in [_plain, _chosen])
          [for (final a in assets) await NativeGlassTabBar.debugDrawSvg(a, 71)],
      ],
    );
    expect(given['icons'], drawn![0]);
    expect(given['selectedIcons'], drawn[1]);
    // Four drawings in each state, none of them empty or the same.
    for (final icons in drawn) {
      expect({for (final Uint8List i in icons) i.join(',')}, hasLength(4));
    }
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(NativeGlassTabBar.hardTimeout);
    await done(t);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      null,
    );
  });
}
