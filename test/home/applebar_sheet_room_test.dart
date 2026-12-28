import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:async';

import 'package:movera_rider/core/constants/appassets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bar_place_174.dart';

/// APPLEBAR 1.1 (owner: keep the first bar 4be92469, adjust only the
/// sheet): one bar top (the measured glass top, else today's bar's own
/// top); the Home sheet at every stop ends 12 pt above it.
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

  tearDown(NativeGlassTabBar.debugResetFailure);

  for (final (size, inset) in const [
    (Size(402, 874), 34.0),
    (Size(375, 667), 0.0),
  ]) {
    testWidgets('one bar top (1.1): today\'s bar top, or the measured glass '
        'top; content ends 12 pt above it at $size', (t) async {
      await scale(t, size);
      final todayTop =
          HomeSheetScroll.barGap(inset) +
          ResSize.h * HomeSheetScroll.barVisible;
      expect(NativeGlassTabBar.barTop.value, isNull);
      expect(HomeSheetScroll.barTopFromBottom(inset), closeTo(todayTop, 1e-9));
      final endOld = HomeSheetScroll.contentEndFromBottom(inset);
      expect(endOld, closeTo(todayTop + 12, 1e-9));
      // A measured glass top 6 pt below the 83 pt frame's top.
      final measured = HomeSheetScroll.barGap(inset) + 83 - 6;
      NativeGlassTabBar.barTop.value = measured;
      final end = HomeSheetScroll.contentEndFromBottom(inset);
      expect(end, closeTo(measured + 12, 1e-9));
      expect(
        HomeSheetScroll.barRise(inset),
        closeTo(end - ResSize.h * (31 + 52.08 + 2), 1e-9),
      );
      // ignore: avoid_print
      print(
        'APPLEBAR 1.1 $size: content end from bottom '
        '${endOld.toStringAsFixed(2)} (today\'s bar) / '
        '${end.toStringAsFixed(2)} (glass top ${measured.toStringAsFixed(2)})',
      );
    });

    for (final textScale in const [1.0, 1.3]) {
      for (final measured in const [true, false]) {
        testWidgets('1.3 two stops at $size text x$textScale '
            '${measured ? 'system bar' : 'today\'s bar'}: down = Where to? + '
            'chips + whole Plan ahead card ending 12 pt above the bar top '
            '(or the 65 % cap); full; content end = bar top - 12', (t) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          t.view.padding = FakeViewPadding(bottom: inset);
          t.view.viewPadding = FakeViewPadding(bottom: inset);
          t.platformDispatcher.textScaleFactorTestValue = textScale;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          // The measured glass top (1.1), as the system bar reports it.
          if (measured) {
            NativeGlassTabBar.barTop.value = HomeSheetScroll.barGap(inset) + 77;
          }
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
                size.height - HomeSheetScroll.barTopFromBottom(inset);
            final sheet = find.byKey(const ValueKey('home-sheet-surface'));
            for (final stop in ['down', 'full']) {
              final clip = t.renderObject<RenderClipRect>(
                find.byKey(const ValueKey('home-sheet-content-clip')),
              );
              final end = clip
                  .localToGlobal(
                    Offset(0, clip.clipper!.getClip(clip.size).bottom),
                  )
                  .dy;
              // Owner: a clear 12 pt between the bar top and the content.
              expect(end, closeTo(barTop - 12, 0.01), reason: stop);
              if (stop == 'down') {
                final top = t.getRect(sheet).top;
                final cap = size.height * (1 - 0.65);
                final card = t.getRect(find.byType(AdvanceBookingCard).first);
                final where = t.getRect(
                  find.byKey(const ValueKey('home-where-to')),
                );
                expect(where.bottom, lessThan(barTop - 12));
                if ((card.bottom - (barTop - 12)).abs() <= 0.6) {
                  // Not capped (fix 1: the picture may have shrunk to reach
                  // the cap exactly): the whole card, its bottom at bar
                  // top - 12.
                  expect(card.bottom, closeTo(barTop - 12, 0.6));
                } else {
                  // Owner "Hide card on small phones": the short stop, Home/
                  // Work/Add 12 pt above the bar, the card wholly below the
                  // content end (never a half card).
                  final chips = t.getRect(
                    find.byKey(const ValueKey('home-saved-places-row')),
                  );
                  expect(top, greaterThanOrEqualTo(cap - 0.6));
                  expect(chips.bottom, closeTo(barTop - 12, 0.6));
                  expect(card.top, greaterThanOrEqualTo(barTop - 12 - 0.6));
                }
                // ignore: avoid_print
                print(
                  'APPLEBAR 1.3 $size x$textScale '
                  '${measured ? 'system' : 'today'}: sheet top '
                  '${top.toStringAsFixed(1)} (${((size.height - top) / size.height * 100).toStringAsFixed(1)} %), '
                  'card bottom ${card.bottom.toStringAsFixed(1)}, '
                  'bar top ${barTop.toStringAsFixed(1)}'
                  '${top <= cap + 0.5 ? ' CAPPED' : ''}',
                );
              } else {
                expect(t.getRect(sheet).top, lessThan(100));
              }
              await t.tap(find.bySemanticsLabel('Toggle home panel').first);
              for (var i = 0; i < 15; i++) {
                await t.pump(const Duration(milliseconds: 100));
              }
            }
          } finally {
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 2));
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }
  }

  // Fable fix 1: on 375x812 and up the down stop shows the WHOLE Plan
  // ahead card under the 65 % cap: its picture shrinks first. The bar top
  // is the glass top the simulator measured (run 48001833150: 402x874 glass
  // at y 748.39 = 125.61 from the bottom; Face ID phones share the bar).
  for (final (size, inset, glassTop) in const [
    (Size(375, 812), 34.0, 125.61),
    (Size(393, 852), 34.0, 125.61),
    (Size(402, 874), 34.0, 125.61),
  ]) {
    testWidgets('fix 1: whole card at the down stop on $size (picture '
        'shrinks, never cut)', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = FakeViewPadding(bottom: inset);
      t.view.viewPadding = FakeViewPadding(bottom: inset);
      addTearDown(t.view.reset);
      NativeGlassTabBar.barTop.value = glassTop;
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        for (var i = 0; i < 12; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final barTop = size.height - glassTop;
        final top = t
            .getRect(find.byKey(const ValueKey('home-sheet-surface')))
            .top;
        final card = t.getRect(find.byType(AdvanceBookingCard).first);
        // ignore: avoid_print
        print(
          'FIX1 $size: sheet top ${top.toStringAsFixed(1)} card bottom '
          '${card.bottom.toStringAsFixed(1)} bar top ${barTop.toStringAsFixed(1)}',
        );
        expect(top, greaterThanOrEqualTo(size.height * 0.35 - 0.6));
        expect(card.bottom, closeTo(barTop - 12, 0.6));
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final measured in const [false, true]) {
    testWidgets('1.4 white from the bar top down, full width, takes the taps '
        'beside the bar; not on Payment or Account '
        '(${measured ? 'system bar top' : 'today\'s bar'})', (t) async {
      const size = Size(402, 874), inset = 34.0;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(bottom: inset);
      t.view.viewPadding = const FakeViewPadding(bottom: inset);
      addTearDown(t.view.reset);
      try {
        await t.pumpWidget(
          MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        );
        if (measured) {
          NativeGlassTabBar.barTop.value = HomeSheetScroll.barGap(inset) + 77;
        }
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final white = find.byKey(const ValueKey('home-bar-white'));
        final r = t.getRect(white);
        final barTop = size.height - HomeSheetScroll.barTopFromBottom(inset);
        expect(r.top, closeTo(barTop, 0.01));
        expect(r.bottom, size.height);
        expect(r.left, 0);
        expect(r.right, size.width);
        // Beside the bar and below it: the white takes the tap.
        for (final p in [
          Offset(4, barTop + 10),
          Offset(size.width - 4, barTop + 10),
          Offset(size.width / 2, size.height - 4),
        ]) {
          final hits = t.hitTestOnBinding(p).path.map((e) => e.target).toList();
          expect(hits, contains(t.renderObject(white)), reason: '$p');
          expect(
            hits,
            isNot(
              contains(
                t.renderObject(
                  find.byKey(const ValueKey('home-sheet-surface')),
                ),
              ),
            ),
            reason: '$p: the sheet below gets nothing',
          );
        }
        for (final tab in ['Payment', 'Account']) {
          await t.tap(
            find
                .descendant(
                  of: find.byKey(const ValueKey('home-tab-bar-surface')),
                  matching: find.text(tab),
                )
                .first,
          );
          for (var i = 0; i < 10; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(white, findsNothing, reason: tab);
        }
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 2));
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  // Fable 2026-12-08: today's bar in both places (the direct fallback, and
  // bottom-aligned in the 62 box while the system bar is made) gives main's
  // rectangle (home_sheet_design_unchanged_test mainRects) at 3 sizes.
  // Owner 2026-12-26: 7 % bigger and lower ([barSince174]).
  for (final (size, top, bottom, main) in const [
    (
      Size(402, 874),
      62.0,
      34.0,
      Rect.fromLTRB(
        59.1744,
        775.3326108374383,
        342.82559999999995,
        831.3891625615763,
      ),
    ),
    (
      Size(390, 844),
      47.0,
      34.0,
      Rect.fromLTRB(
        57.408,
        747.552315270936,
        332.59200000000004,
        801.6847290640394,
      ),
    ),
    (
      Size(320, 568),
      0.0,
      0.0,
      Rect.fromLTRB(47.104000000000006, 497.382, 272.89599999999996, 541.65),
    ),
  ]) {
    for (final inBox in const [false, true]) {
      testWidgets(
        'today\'s bar ${inBox ? 'in the 62 box (system bar being '
                  'made)' : 'direct (fallback)'} at $size = main\'s rectangle',
        (t) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          t.view.physicalSize = size;
          t.view.devicePixelRatio = 1;
          t.view.padding = FakeViewPadding(top: top, bottom: bottom);
          t.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
          addTearDown(t.view.reset);
          NativeGlassTabBar.debugSupported = inBox;
          if (inBox) {
            // The view is never made: today's bar stays in the box.
            t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
              SystemChannels.platform_views,
              (call) => call.method == 'create'
                  ? Completer<Object?>().future
                  : Future<Object?>.value(),
            );
          }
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
              await t.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 30)),
              );
              await t.pump(const Duration(milliseconds: 50));
            }
            if (inBox) {
              expect(find.byType(NativeGlassTabBar), findsOneWidget);
            } else {
              expect(find.byType(NativeGlassTabBar), findsNothing);
            }
            final r = t.getRect(
              find.byKey(const ValueKey('home-tab-bar-surface')).last,
            );
            final want = barSince174(main, screen: size.height, inset: bottom);
            expect(r.left, closeTo(want.left, 1e-6));
            expect(r.top, closeTo(want.top, 1e-6));
            expect(r.right, closeTo(want.right, 1e-6));
            expect(r.bottom, closeTo(want.bottom, 1e-6));
            if (inBox) {
              // APPLEBAR 1.2: the system bar's view grows upward only, to
              // UIKit's 83 pt bar (no dead strip).
              final v = t.getRect(find.byType(UiKitView));
              final slot = ResSize.h * 62;
              // Apple's view: the full 13 lower (its glass is its top 62).
              expect(v.bottom, closeTo(main.bottom + 13, 1e-6));
              expect(
                v.height,
                closeTo(math.max(NativeGlassTabBar.uiTabBarHeight, slot), 0.5),
              );
            }
          } finally {
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 3));
            t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
              SystemChannels.platform_views,
              null,
            );
            debugDefaultTargetPlatformOverride = null;
          }
        },
      );
    }
  }

  // APPLEBAR step 2 (C5 v2, owner 2026-12-07): the checked-in normal and
  // selected pictures, the template flags, the inks; a new language sends
  // the labels (and pictures) again on the same view.
  testWidgets('step 2: 4 normal + 4 selected C5 v2 pictures, normal = '
      'template (grey), selected = baked (locked to light), systemBlue '
      'title; a new language re-sends the items', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.debugSupported = true;
    final sent = <MethodCall>[];
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) async {
          sent.add(call);
          if (call.method == 'measure') {
            return {'windowHeight': 874.0, 'glassY': 772.0};
          }
          return null;
        },
      );
    }
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
    Widget bar(String lang) => MaterialApp(
      home: NativeGlassTabBar(
        fallback: const SizedBox(),
        selectedIndex: 0,
        nativeIcons: const ['home', 'payment', 'schedule', 'account'],
        entries: [
          for (final l in ['Home', 'Payment', 'Schedule', 'Account'])
            LiquidGlassNavEntry(
              iconAsset: 'assets/icons/solar_home.svg',
              label: '$lang $l',
              onTap: () {},
            ),
        ],
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await t.pump();
      }
    }

    try {
      await t.pumpWidget(bar('en'));
      await settle();
      final p =
          t.widget<UiKitView>(find.byType(UiKitView)).creationParams
              as Map<String, Object?>;
      expect((p['icons']! as List).length, 4);
      expect((p['selectedIcons']! as List).length, 4);
      expect(p['template'], [true, true, true, true]);
      expect(p['selectedTemplate'], [false, false, false, false]);
      expect(p['selectedInkSystemBlue'], isTrue);
      expect(p['selectedInk'], 0xFF007AFF);
      expect(p['unselectedInk'], NativeGlassTabBar.unselectedInk.toARGB32());
      expect(p['iconScale'], anyOf(1.0, 2.0, 3.0));
      // Each picture is the checked-in asset, not a drawn SVG.
      for (final (i, n) in ['home', 'payment', 'schedule', 'account'].indexed) {
        final dir = switch (p['iconScale']) {
          3.0 => '3.0x/',
          2.0 => '2.0x/',
          _ => '',
        };
        final normal = (await t.runAsync(
          () => rootBundle.load('assets/applebar/$dir$n.png'),
        ))!;
        final selected = (await t.runAsync(
          () => rootBundle.load('assets/applebar/$dir${n}_selected.png'),
        ))!;
        expect((p['icons']! as List)[i], normal.buffer.asUint8List());
        expect((p['selectedIcons']! as List)[i], selected.buffer.asUint8List());
      }
      sent.clear();
      await t.pumpWidget(bar('sv'));
      await settle();
      final items = sent.where((c) => c.method == 'items').toList();
      expect(items, hasLength(1));
      final a = items.single.arguments as Map<Object?, Object?>;
      expect(a['labels'], [
        'sv Home',
        'sv Payment',
        'sv Schedule',
        'sv Account',
      ]);
      expect((a['selectedIcons']! as List).length, 4);
    } finally {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      for (var i = 0; i < 200; i++) {
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('movera/glass_tab_bar_$i'),
          null,
        );
      }
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        null,
      );
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('icons (owner 2026-12-08, approved mockup): Home, Payment, '
      'Schedule = today\'s outlines as templates; Account = its own blue '
      'picture as on 4be92469; selected systemBlue, others today\'s grey', (
    t,
  ) async {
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
    expect(p['template'], [true, false]);
    expect(p.containsKey('selectedIcons'), isFalse);
    expect(p['selectedInkSystemBlue'], isTrue);
    expect(p['selectedInk'], 0xFF007AFF);
    expect(p['unselectedInk'], NativeGlassTabBar.unselectedInk.toARGB32());
    await t.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the drawn colour icons (owner 2026-12-24): Apple\'s bar gets '
      'them in their own colours, chosen or not; blue and black words', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.debugSupported = true;
    // The view is never made: only what it would be given counts.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) => call.method == 'create'
          ? Completer<Object?>().future
          : Future<Object?>.value(),
    );
    await t.pumpWidget(
      MaterialApp(
        home: NativeGlassTabBar(
          fallback: const SizedBox(),
          selectedIndex: 0,
          entries: [
            for (final a in [
              AppAssets.tabHome,
              AppAssets.tabCard,
              AppAssets.tabClock,
              AppAssets.tabPerson,
            ])
              LiquidGlassNavEntry(
                iconAsset: a,
                selectedIconAsset: a,
                selectedIconInColor: true,
                tintIcon: false,
                label: a,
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
    // Not a template: AppDelegate.swift shows it .alwaysOriginal.
    expect(p['template'], [false, false, false, false]);
    expect(p['selectedTemplate'], [false, false, false, false]);
    expect(p['icons'], p['selectedIcons']);
    expect(p['selectedInk'], NativeGlassTabBar.tabBlue.toARGB32());
    expect(p['unselectedInk'], NativeGlassTabBar.tabBlack.toARGB32());
    // Really drawn in colour, and as big as before: 22 pt at 3x.
    expect(p['iconScale'], 3);
    for (final png in p['icons']! as List<Uint8List>) {
      await t.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png);
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (71, 71));
        final data = (await image.toByteData())!.buffer.asUint8List();
        var coloured = 0;
        for (var i = 0; i < data.length; i += 4) {
          final rgb = [data[i], data[i + 1], data[i + 2]]..sort();
          if (data[i + 3] == 255 && rgb.last - rgb.first > 40) coloured++;
        }
        expect(coloured, greaterThan(200));
      });
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(NativeGlassTabBar.hardTimeout);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      null,
    );
    debugDefaultTargetPlatformOverride = null;
  });
}
