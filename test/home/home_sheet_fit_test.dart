import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import '../ride_selection/real_fonts.dart';

/// Home sheet v3e, step 4 (owner "ALL must be on the screen"): at full the
/// page fits between the capsule and the tab bar with no scrolling at
/// normal text size (the picture 66 -> 58 and the journey cards 80 -> 72
/// take what the fixed parts leave), and a drag that starts on the content
/// moves the sheet one stop, on iOS and Android alike. Only large text that
/// cannot fit scrolls, and only at full.
void main() {
  // HOME-RECENT: the tests above the last loop pin today's Home (the
  // journey cards) with the Recent flag off; the last loop runs flag on.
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

  double fadeStart(WidgetTester tester) {
    final clip = tester.renderObject<RenderClipRect>(
      find.byKey(const ValueKey('home-sheet-content-clip')),
    );
    final end = clip
        .localToGlobal(Offset(0, clip.clipper!.getClip(clip.size).bottom))
        .dy;
    // APPLEBAR 1.3: the 12 pt white gap above the bar replaces the soft
    // fade when the page fits, so content may reach the content end.
    return end;
  }

  Iterable<ScrollableState> verticalScrollables(WidgetTester tester) => tester
      .stateList<ScrollableState>(
        find.descendant(of: sheetFinder, matching: find.byType(Scrollable)),
      )
      .where((s) => s.axisDirection == AxisDirection.down);

  Rect journeyCard(WidgetTester tester, String title) => tester.getRect(
    find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first,
  );

  double pictureHeight(WidgetTester tester) => tester
      .getSize(
        find
            .descendant(
              of: find.byType(AdvanceBookingCard),
              matching: find.byType(Image),
            )
            .first,
      )
      .height;

  const platforms = [TargetPlatform.iOS, TargetPlatform.android];
  const phones = <(Size, double, double)>[
    (Size(375, 667), 20, 0),
    (Size(390, 844), 47, 34),
    (Size(402, 874), 62, 34),
  ];

  for (final platform in platforms) {
    final p = platform.name;
    for (final (size, top, bottom) in phones) {
      final small = size.height < 800;
      for (final promotion in [false, true]) {
        for (final banner in [false, true]) {
          final name =
              '$p $size${promotion ? ' promotion' : ''}${banner ? ' banner' : ''}';
          testWidgets('$name: full fits with no scrolling', (tester) async {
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
            expect(verticalScrollables(tester), isEmpty, reason: 'no scroll');
            final last = journeyCard(tester, 'Highly rated chauffeur');
            expect(last.bottom, lessThanOrEqualTo(fadeStart(tester) + 0.01));
            final h = ResSize.h;
            final picture = pictureHeight(tester);
            final journey = last.height;
            expect(picture, inInclusiveRange(58 * h - 0.01, 66 * h + 0.01));
            expect(journey, inInclusiveRange(72 * h - 0.01, 80 * h + 0.01));
            if (!promotion && !banner) {
              // The largest sizes, on 375x667 too since the bar stands lower
              // (owner 2026-12-26) with this test's stand-in Roboto, a
              // little narrower than the real Poppins.
              expect(picture, closeTo(66 * h, 0.5));
              expect(journey, closeTo(80 * h, 0.5));
              final bar = tester.getRect(
                find.byKey(const ValueKey('home-tab-bar-surface')),
              );
              final spare = bar.top - last.bottom;
              // ignore: avoid_print
              print(
                'FITREPORT $name picture ${(picture / h).toStringAsFixed(1)} '
                'journey ${(journey / h).toStringAsFixed(1)} design pt, '
                'ends ${spare.toStringAsFixed(1)} pt above the bar',
              );
              if (small) expect(spare, inInclusiveRange(10, 40));
            }
            // Never stretched: the picture covers its box.
            final image = tester.widget<Image>(
              find
                  .descendant(
                    of: find.byType(AdvanceBookingCard),
                    matching: find.byType(Image),
                  )
                  .first,
            );
            expect(image.fit, BoxFit.cover);
            // Section gap: 9 design pt between Where to? and the places.
            final card = tester.getRect(cardFinder);
            final places = tester.getRect(find.text('Set Home').first);
            expect(places.top - card.bottom, greaterThan(9 * h - 0.5));
            await done(tester);
          });
        }
      }
    }

    // Fable, final read: at full the promotion row has faded out and takes
    // no height, so it does not change the picture sizes.
    for (final (size, top, bottom) in phones) {
      testWidgets('$p $size: at full, a promotion does not change the '
          'picture sizes', (tester) async {
        Future<(double, double)> sizes(bool promotion) async {
          await pumpHome(
            tester,
            platform: platform,
            size: size,
            top: top,
            bottom: bottom,
            promotion: promotion,
          );
          await stopsOf(tester);
          final r = (
            pictureHeight(tester),
            journeyCard(tester, 'Highly rated chauffeur').height,
          );
          await done(tester);
          return r;
        }

        final without = await sizes(false);
        final withPromo = await sizes(true);
        expect(withPromo.$1, closeTo(without.$1, 0.01));
        expect(withPromo.$2, closeTo(without.$2, 0.01));
      });
    }

    // Fable, final read: where the banner row is left out (the owner
    // decides on banners). Logged as home.sheet_fit.banners_hidden.
    testWidgets('$p: where the banner row is left out at full', (tester) async {
      final hidden = <String>[];
      for (final (size, top, bottom) in phones) {
        for (final promotion in [false, true]) {
          await pumpHome(
            tester,
            platform: platform,
            size: size,
            top: top,
            bottom: bottom,
            promotion: promotion,
            banner: true,
          );
          await stopsOf(tester);
          final shown = find
              .byKey(const Key('content-banners'))
              .evaluate()
              .isNotEmpty;
          if (!shown) hidden.add('$size${promotion ? ' promotion' : ''}');
          expect(verticalScrollables(tester), isEmpty);
          await done(tester);
        }
      }
      // ignore: avoid_print
      print('BANNERS-HIDDEN $p ${hidden.isEmpty ? 'none' : hidden.join('; ')}');
      // Recorded 2026-12-05: with today's page the 126 pt banner row does
      // not fit at full on any of these phones, so it is left out on all
      // six (reported to the owner). A change to this list must be seen.
      expect(hidden, hasLength(6), reason: '$hidden');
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
          await g.moveBy(Offset(0, down ? 8 : -30));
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

    // Confirm (Fable): the fit does not jump. The sizes are fitted to full,
    // so they are the same on every frame from stop 3 to full.
    testWidgets('$p: no size jump from stop 3 to full, frame by frame', (
      tester,
    ) async {
      await pumpHome(tester, platform: platform);
      for (var s = 0; s < 1; s++) {
        await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
        await frames(tester, 15);
      }
      final first = pictureHeight(tester);
      await tester.flingFrom(grab(tester), const Offset(0, -80), 2000);
      for (var k = 0; k < 40; k++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(pictureHeight(tester), closeTo(first, 0.01), reason: 'frame $k');
      }
      await done(tester);
    });

    // Confirm (Fable): at large text the switch to a scroll view at full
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
        find
            .descendant(
              of: find.byType(AdvanceBookingCard),
              matching: find.byType(Image),
            )
            .first,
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
            find
                .descendant(
                  of: find.byType(AdvanceBookingCard),
                  matching: find.byType(Image),
                )
                .first,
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

    testWidgets('$p 402x874: at both stops nothing is cut mid-element at '
        'the content edge', (tester) async {
      await pumpHome(tester, platform: platform);
      for (var s = 0; s < 2; s++) {
        final end = fadeStart(tester);
        for (final f in [
          cardFinder,
          find.byType(AdvanceBookingCard),
          find.text('Highly rated chauffeur'),
        ]) {
          if (f.evaluate().isEmpty) continue;
          // Only what is drawn: the detail fades in toward full.
          final faded = tester
              .widgetList<Opacity>(
                find.ancestor(of: f.first, matching: find.byType(Opacity)),
              )
              .any((o) => o.opacity < 0.05);
          if (faded) continue;
          final r = tester.getRect(f.first);
          final cut = r.top < end - 1 && r.bottom > end + 1;
          expect(cut, isFalse, reason: 'stop ${s + 1}: $r cut at $end');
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
            tester.getCenter(find.byType(AdvanceBookingCard)),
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
      await tester.tap(find.text('Comfort car'));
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
        find.text('Highly rated chauffeur'),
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
      await frames(tester, 15);
      expect(sheetTop(tester), closeTo(stop3, 0.5));
      expect(verticalScrollables(tester), isEmpty, reason: 'below full');
      await done(tester);
    });
  }
  // HOME-RECENT, the Home riders will see (flag on): with 0 or 3 recent
  // places, full shows no overflow on every phone, with and without a
  // promotion and a banner; it fits with no scrolling except 3 rows on
  // 375x667 (see OPEN below); the last item (the last Recent row, or Plan
  // ahead with none) ends above the content end.
  for (final platform in platforms) {
    for (final (size, top, bottom) in [
      ...phones,
      // Three Recent rows fit on 375x667 since the bar stands lower (owner
      // 2026-12-26); a shorter phone still scrolls them.
      (const Size(375, 640), 20.0, 0.0),
    ]) {
      for (final count in const [0, 3]) {
        for (final extras in [false, true]) {
          final name =
              'Recent on, $count recent: ${platform.name} $size'
              '${extras ? ' promotion banner' : ''}';
          testWidgets('$name: full fits with no scrolling', (tester) async {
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
            expect(find.byType(HomeJourneySection), findsNothing);
            // Owner 2026-12-12 ("A but scroll only the addresses"): on
            // a 640 high phone three Recent rows do not fit at full even with the Plan
            // ahead picture at its 58 pt floor, so the rows scroll inside
            // their own area and the page does not scroll. Everywhere else
            // the rows are not capped and Plan ahead keeps its largest
            // picture on tall phones.
            final short = size.height < 660 && count == 3;
            final list = find.byKey(const ValueKey('home-recent-list'));
            final inner = find.byKey(const ValueKey('home-recent-list-scroll'));
            final pageScrolls = verticalScrollables(tester).where(
              (s) => find
                  .ancestor(of: find.byWidget(s.widget), matching: inner)
                  .evaluate()
                  .isEmpty,
            );
            expect(pageScrolls, isEmpty, reason: 'the page never scrolls');
            if (short) {
              expect(list, findsOneWidget, reason: 'the rows scroll inside');
              // The picture at its floor (the list keeps 1 pt to spare).
              expect(
                pictureHeight(tester),
                inInclusiveRange(58 * ResSize.h - 0.5, 58 * ResSize.h + 1.5),
              );
              final area = tester.getRect(list);
              expect(area.bottom, lessThanOrEqualTo(fadeStart(tester) + 0.01));
            } else if (size.height < 800 && list.evaluate().isNotEmpty) {
              // 375x667 is on the edge: the phone's own row height decides
              // (a point or two) whether the three rows scroll or just fit.
              final area = tester.getRect(list);
              expect(area.bottom, lessThanOrEqualTo(fadeStart(tester) + 0.01));
            } else {
              expect(list, findsNothing);
              final last = tester.getRect(
                count > 0
                    ? find.byKey(ValueKey('home-recent-${count - 1}'))
                    : find.byType(AdvanceBookingCard),
              );
              // Half a point is Home's own rounding (_recentCap).
              expect(
                last.bottom,
                lessThanOrEqualTo(
                  fadeStart(tester) + (size.height < 800 ? 0.5 : 0.01),
                ),
              );
              if (size.height >= 800) {
                expect(
                  pictureHeight(tester),
                  closeTo(66 * ResSize.h, 0.5),
                  reason: 'Plan ahead keeps its largest picture',
                );
              }
            }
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
