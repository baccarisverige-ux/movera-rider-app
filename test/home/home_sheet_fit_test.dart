import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_address_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_for_you.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import '../ride_selection/real_fonts.dart';

/// Home's sheet in the new rider design (owner 2027-01-02): at full the page
/// under the top row scrolls, down to its last card, which then stands clear
/// of the glass bar; below full nothing scrolls and a drag that starts on
/// the content moves the sheet one stop, on iOS and Android alike.
/// (Before: the whole page had to fit at full, pictures shrinking for it.)
void main() {
  // The tests above the last loop run with the Recent flag off; the last
  // loop runs flag on.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _textFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    AppScope.instance.promotion.value = null;
    AppScope.instance.content.debugSetContent(RiderContent.empty);
  });

  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));
  final cardFinder = find.byType(WhereToCard);

  Future<void> frames(WidgetTester tester, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    required TargetPlatform platform,
    Size size = const Size(402, 874),
    double top = 62,
    double bottom = 34,
    bool promotion = false,
    bool banner = false,
    double textScale = 1,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    addTearDown(tester.view.reset);
    if (textScale != 1) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
    if (promotion) {
      AppScope.instance.promotion.value = const RiderPromotion(
        id: 'promo-1',
        title: 'Welcome',
        percentOff: 20,
        ridesLeft: 3,
        ridesTotal: 3,
      );
      await frames(tester, 15);
    }
    if (banner) {
      AppScope.instance.content.debugSetContent(
        RiderContent.fromJson({
          'items': [
            {
              'slot': 'rider-banner-1',
              'zoneId': 'Z001',
              'version': 1,
              'publishedAt': '2026-10-28T08:00:00Z',
              'title': 'Banner',
              'text': {'en': 'Text en', 'sv': 'Text sv'},
            },
          ],
        })!,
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

  Future<List<double>> stopsOf(WidgetTester tester) async {
    final tops = <double>[sheetTop(tester)];
    // APPLEBAR 1.3 (owner "Only 2 stops"): down, full.
    for (var s = 0; s < 1; s++) {
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      await frames(tester, 15);
      tops.add(sheetTop(tester));
    }
    return tops;
  }

  Iterable<ScrollableState> verticalScrollables(WidgetTester tester) => tester
      .stateList<ScrollableState>(
        find.descendant(of: sheetFinder, matching: find.byType(Scrollable)),
      )
      .where((s) => s.axisDirection == AxisDirection.down);

  double barTop(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('home-tab-bar-surface'))).top;

  final lastCard = find.byKey(const ValueKey('home-ride-electric'));

  /// Scrolls the page at full to its end and reads the last card there.
  Future<Rect> endOfPage(WidgetTester tester) async {
    final page = verticalScrollables(tester).single.position;
    page.jumpTo(page.maxScrollExtent);
    await frames(tester, 2);
    expect(page.maxScrollExtent, greaterThan(0));
    return tester.getRect(lastCard);
  }

  const platforms = [TargetPlatform.iOS, TargetPlatform.android];
  const phones = <(Size, double, double)>[
    (Size(375, 667), 20, 0),
    (Size(390, 844), 47, 34),
    (Size(402, 874), 62, 34),
  ];

  for (final platform in platforms) {
    final p = platform.name;
    for (final (size, top, bottom) in phones) {
      for (final promotion in [false, true]) {
        for (final banner in [false, true]) {
          final name =
              '$p $size${promotion ? ' promotion' : ''}${banner ? ' banner' : ''}';
          testWidgets('$name: full scrolls to the last card', (tester) async {
            await pumpHome(
              tester,
              platform: platform,
              size: size,
              top: top,
              bottom: bottom,
              promotion: promotion,
              banner: banner,
            );
            await stopsOf(tester);
            expect(sheetTop(tester), closeTo(0, 0.5), reason: 'at full');
            expect(tester.takeException(), isNull, reason: 'no overflow');
            // Promotion and banner have their own place on the page.
            expect(
              find.byKey(const Key('content-banners')),
              banner ? findsOneWidget : findsNothing,
            );
            final card = tester.getRect(cardFinder);
            final places = tester.getRect(find.byType(HomeAddressCard));
            expect(places.top, greaterThan(card.bottom), reason: 'no overlap');
            final last = await endOfPage(tester);
            expect(
              last.bottom,
              lessThan(barTop(tester)),
              reason: 'the last card ends clear of the bar',
            );
            expect(tester.takeException(), isNull, reason: 'at the end');
            await done(tester);
          });
        }
      }
    }

    // A promotion or a banner never takes a card away: everything stays on
    // the page, on every phone. (Before: the banner row was left out at
    // full where it did not fit.)
    testWidgets('$p: a promotion and a banner take nothing off the page', (
      tester,
    ) async {
      for (final (size, top, bottom) in phones) {
        await pumpHome(
          tester,
          platform: platform,
          size: size,
          top: top,
          bottom: bottom,
          promotion: true,
          banner: true,
        );
        await stopsOf(tester);
        expect(find.byKey(const Key('content-banners')), findsOneWidget);
        expect(find.byType(HomeAddressCard), findsOneWidget);
        expect(find.byType(HomeForYou), findsOneWidget);
        expect(lastCard, findsOneWidget, reason: '$size');
        await done(tester);
      }
    });

    for (final down in [false, true]) {
      testWidgets('$p: catch a gliding sheet, drag, flick '
          '${down ? 'down' : 'up'}: the next stop that way', (tester) async {
        await pumpHome(tester, platform: platform);
        final want = await stopsOf(tester);
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('home-tab-bar-surface')),
            matching: find.text('Home'),
          ),
        );
        await frames(tester, 15);
        // Low -> stop 2 glide, caught on the way.
        await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
        await tester.pump(const Duration(milliseconds: 40));
        final g = await tester.startGesture(grab(tester));
        await tester.pump(const Duration(milliseconds: 50));
        for (var k = 0; k < 6; k++) {
          // 2 stops: the drag up goes past half way to full.
          await g.moveBy(Offset(0, down ? 8 : -45));
          await tester.pump(const Duration(milliseconds: 8));
        }
        await g.up();
        await frames(tester, 15);
        expect(sheetTop(tester), closeTo(want[down ? 0 : 1], 0.5));
        await done(tester);
      });
    }

    // Fable, final read: the hold's safety exits. The finger never lifts
    // (a missed pointer-up); the sheet must still end on a stop.
    Future<TestGesture> hold(WidgetTester tester) async {
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      await tester.pump(const Duration(milliseconds: 40));
      final g = await tester.startGesture(grab(tester));
      await tester.pump(const Duration(milliseconds: 50));
      final held = sheetTop(tester);
      await frames(tester, 3);
      expect(sheetTop(tester), closeTo(held, 0.1), reason: 'held');
      return g;
    }

    // APPLEBAR 1.3: the down stop comes from the content (this test's
    // stand-in font differs from the app's), read at launch; full at 0.
    var stops402 = <double>[0, 0];
    double sheetTopAny(WidgetTester tester) => tester
        .getRect(
          find.byKey(const ValueKey('home-sheet-surface'), skipOffstage: false),
        )
        .top;
    void expectOnStop(WidgetTester tester, String why) {
      final t = sheetTopAny(tester);
      expect(
        stops402.any((s) => (s - t).abs() < 1),
        isTrue,
        reason: '$why: sheet top $t',
      );
    }

    testWidgets('$p: a route over Home ends the hold', (tester) async {
      await pumpHome(tester, platform: platform);
      stops402 = [sheetTop(tester), 0.0];
      final g = await hold(tester);
      unawaited(
        moveraNavigatorKey.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ),
      );
      await frames(tester, 15);
      expectOnStop(tester, 'route');
      await g.cancel();
      await done(tester);
    });

    testWidgets('$p: a tab ends the hold', (tester) async {
      await pumpHome(tester, platform: platform);
      stops402 = [sheetTop(tester), 0.0];
      final g = await hold(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('home-tab-bar-surface')),
          matching: find.text('Payment'),
        ),
      );
      await frames(tester, 15);
      expectOnStop(tester, 'tab');
      await g.cancel();
      await done(tester);
    });

    testWidgets('$p: the background ends the hold', (tester) async {
      await pumpHome(tester, platform: platform);
      stops402 = [sheetTop(tester), 0.0];
      final g = await hold(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await frames(tester, 2);
      // No frames run in the background; the release has started, and on
      // return the sheet is on a stop (not frozen in the hold).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await frames(tester, 15);
      expectOnStop(tester, 'background');
      await g.cancel();
      await done(tester);
    });

    testWidgets('$p: a programmatic move during a hold wins', (tester) async {
      await pumpHome(tester, platform: platform);
      stops402 = [sheetTop(tester), 0.0];
      final g = await hold(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('home-tab-bar-surface')),
          matching: find.text('Home'),
        ),
      );
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(stops402[0], 1));
      await g.up();
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(stops402[0], 1), reason: 'still low');
      await done(tester);
    });

    // Confirm (Fable): nothing jumps. The parts of the page keep their size
    // and their distance on every frame from the middle stop to full.
    testWidgets('$p: no size jump from the middle stop to full, frame by '
        'frame', (tester) async {
      await pumpHome(tester, platform: platform);
      (double, double, double) parts() {
        final search = tester.getRect(cardFinder);
        final card = tester.getRect(find.byType(HomeAddressCard));
        return (search.height, card.height, card.top - search.bottom);
      }

      final first = parts();
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      for (var k = 0; k < 40; k++) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = parts();
        expect(now.$1, closeTo(first.$1, 0.01), reason: 'frame $k');
        expect(now.$2, closeTo(first.$2, 0.01), reason: 'frame $k');
        expect(now.$3, closeTo(first.$3, 0.01), reason: 'frame $k');
      }
      await done(tester);
    });

    // Confirm (Fable): the switch to a scroll view at full
    // keeps the pictures and the banners (no reload).
    testWidgets('$p: the scroll view at large text keeps the content', (
      tester,
    ) async {
      await pumpHome(
        tester,
        platform: platform,
        size: const Size(375, 667),
        top: 20,
        bottom: 0,
        textScale: 2,
        banner: true,
      );
      final imageBefore = tester.state(
        find.descendant(of: lastCard, matching: find.byType(Image)).first,
      );
      final bannerBefore = tester.state(
        find
            .descendant(
              of: find.byKey(const Key('content-banners')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.flingFrom(grab(tester), const Offset(0, -900), 3000);
      await frames(tester, 15);
      expect(verticalScrollables(tester), hasLength(1), reason: 'scrolls');
      expect(
        identical(
          tester.state(
            find.descendant(of: lastCard, matching: find.byType(Image)).first,
          ),
          imageBefore,
        ),
        isTrue,
        reason: 'the picture is not reloaded',
      );
      expect(
        identical(
          tester.state(
            find
                .descendant(
                  of: find.byKey(const Key('content-banners')),
                  matching: find.byType(Scrollable),
                )
                .first,
          ),
          bannerBefore,
        ),
        isTrue,
        reason: 'the banners are not rebuilt from scratch',
      );
      await done(tester);
    });

    testWidgets('$p 402x874: at both stops Where to? and the addresses stand '
        'whole above the bar', (tester) async {
      await pumpHome(tester, platform: platform);
      for (var s = 0; s < 2; s++) {
        for (final f in [cardFinder, find.byType(HomeAddressCard)]) {
          expect(
            tester.getRect(f).bottom,
            lessThan(barTop(tester)),
            reason: 'stop ${s + 1}',
          );
        }
        await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
        await frames(tester, 15);
      }
      await done(tester);
    });

    for (final dy in [400.0, 900.0, 1600.0]) {
      for (final fling in [true, false]) {
        testWidgets('$p: a ${fling ? 'flick' : 'still release'} of $dy from '
            'the content moves one stop each time', (tester) async {
          await pumpHome(tester, platform: platform);
          final tops = <double>[sheetTop(tester)];
          final want = await stopsOf(tester);
          await tester.tap(
            find.descendant(
              of: find.byKey(const ValueKey('home-tab-bar-surface')),
              matching: find.text('Home'),
            ),
          );
          await frames(tester, 15);
          for (var s = 0; s < 1; s++) {
            final from = s == 0
                ? tester.getCenter(cardFinder)
                : tester.getCenter(cardFinder);
            if (fling) {
              await tester.flingFrom(from, Offset(0, -dy), 3000);
            } else {
              final g = await tester.startGesture(from);
              for (var k = 0; k < 20; k++) {
                await g.moveBy(Offset(0, -dy / 20));
                await tester.pump(const Duration(milliseconds: 16));
              }
              await tester.pump(const Duration(milliseconds: 300));
              await g.up();
            }
            await frames(tester, 15);
            tops.add(sheetTop(tester));
            expect(
              sheetTop(tester),
              closeTo(want[s + 1], 0.5),
              reason: '$tops',
            );
          }
          // From full, a drag down on the content lands on the down stop.
          await tester.flingFrom(
            tester.getCenter(cardFinder),
            Offset(0, dy),
            3000,
          );
          await frames(tester, 15);
          expect(sheetTop(tester), closeTo(want[0], 0.5));
          await done(tester);
        });
      }
    }

    testWidgets('$p: taps still work; a small slip does not move the sheet', (
      tester,
    ) async {
      await pumpHome(tester, platform: platform);
      final low = sheetTop(tester);
      final g = await tester.startGesture(tester.getCenter(cardFinder));
      await g.moveBy(const Offset(0, -5));
      await tester.pump(const Duration(milliseconds: 16));
      expect(sheetTop(tester), closeTo(low, 0.5), reason: 'a slip');
      await g.up();
      await frames(tester, 10);
      expect(find.byType(RoutePickerPage), findsOneWidget);
      await done(tester);
      await pumpHome(tester, platform: platform);
      await stopsOf(tester);
      await endOfPage(tester);
      await tester.tapAt(tester.getTopLeft(lastCard) + const Offset(40, 30));
      await frames(tester, 10);
      expect(find.byType(RoutePickerPage), findsOneWidget);
      await done(tester);
    });

    testWidgets('$p 375x667 text x2: only at full the content scrolls; '
        'drags keep the one-stop rule', (tester) async {
      await pumpHome(
        tester,
        platform: platform,
        size: const Size(375, 667),
        top: 20,
        bottom: 0,
        textScale: 2,
      );
      // APPLEBAR 1.3: 2 stops, down and full.
      final stop3 = sheetTop(tester);
      expect(verticalScrollables(tester), isEmpty, reason: 'down');
      await tester.flingFrom(grab(tester), const Offset(0, -900), 3000);
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(0, 0.5));
      expect(verticalScrollables(tester), hasLength(1), reason: 'at full');
      // Every element can be reached.
      await tester.scrollUntilVisible(
        lastCard,
        100,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await frames(tester, 5);
      expect(sheetTop(tester), closeTo(0, 0.5), reason: 'scrolling keeps full');
      // Scrolled part-way: a drag down scrolls the content first.
      final scroll = verticalScrollables(tester).single.position;
      expect(scroll.pixels, greaterThan(50));
      final before = scroll.pixels;
      await tester.dragFrom(const Offset(180, 300), const Offset(0, 40));
      await frames(tester, 10);
      expect(sheetTop(tester), closeTo(0, 0.5));
      expect(scroll.pixels, lessThan(before));
      // Back to the top, then a drag down lowers the sheet one stop.
      scroll.jumpTo(0);
      await frames(tester, 2);
      await tester.flingFrom(
        const Offset(180, 300),
        const Offset(0, 900),
        3000,
      );
      // The spring's tail runs about 2 s at 100 ms frames.
      await frames(tester, 30);
      expect(sheetTop(tester), closeTo(stop3, 0.5));
      expect(verticalScrollables(tester), isEmpty, reason: 'below full');
      await done(tester);
    });
  }
  // The Home riders will see (Recent flag on): with 0 or 3 recent places the
  // address card shows the chosen place and at most two of them, and full
  // scrolls to the last card on every phone, with and without a promotion
  // and a banner. (Before: three recents, in their own little scroll area
  // on small phones.)
  for (final platform in platforms) {
    for (final (size, top, bottom) in [
      ...phones,
      (const Size(375, 640), 20.0, 0.0),
    ]) {
      for (final count in const [0, 3]) {
        for (final extras in [false, true]) {
          final name =
              'Recent on, $count recent: ${platform.name} $size'
              '${extras ? ' promotion banner' : ''}';
          testWidgets('$name: full scrolls to the last card', (tester) async {
            HomeRecentPlaces.enabled = true;
            if (count > 0) {
              SharedPreferences.setMockInitialValues({
                'movera_recent_addresses': const [
                  'Arlanda Airport, 190 45 Stockholm-Arlanda',
                  'Mall of Scandinavia, Stjärntorget 2, Solna',
                  'Odenplan, Stockholm',
                ],
              });
            }
            await pumpHome(
              tester,
              platform: platform,
              size: size,
              top: top,
              bottom: bottom,
              promotion: extras,
              banner: extras,
            );
            await stopsOf(tester);
            expect(sheetTop(tester), closeTo(0, 0.5), reason: 'at full');
            expect(tester.takeException(), isNull, reason: 'no overflow');
            for (var i = 0; i < 3; i++) {
              expect(
                find.byKey(ValueKey('home-recent-$i')),
                count > 0 && i < 2 ? findsOneWidget : findsNothing,
              );
            }
            final last = await endOfPage(tester);
            expect(last.bottom, lessThan(barTop(tester)));
            expect(tester.takeException(), isNull, reason: 'at the end');
            await done(tester);
          });
        }
      }
    }
  }
}

/// The fit depends on real text metrics: the test font draws every glyph as
/// a square and wraps far more than any real font. The app's Poppins is not
/// in the repo (assets/google_fonts/README.md), so the Roboto that ships
/// with the Flutter SDK stands in under Poppins' family names. The app
/// itself measures its content at run time, whatever the font.
Future<void> _textFonts() async {
  final root = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String file) async =>
      ByteData.sublistView(File('$dir/$file').readAsBytesSync());
  for (final (family, file) in [
    ('Poppins_regular', 'Roboto-Regular.ttf'),
    ('Poppins_300', 'Roboto-Light.ttf'),
    ('Poppins_500', 'Roboto-Medium.ttf'),
    ('Poppins_600', 'Roboto-Medium.ttf'),
    ('Poppins_700', 'Roboto-Bold.ttf'),
    ('Poppins_800', 'Roboto-Bold.ttf'),
    ('Roboto', 'Roboto-Regular.ttf'),
  ]) {
    await (FontLoader(family)..addFont(bytes(file))).load();
  }
  // Owner 2026-12-21: the app text is Inter (pubspec.yaml fonts).
  await loadAppInter();
}
