import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_location_notice.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_map_layer.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/saved_places/domain/saved_place.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';

import '../fixtures/fake_maps_platform.dart';

/// HOME-LOW-STOP-TUCK (owner 2026-12-08, TF 48037822004, approved mockup
/// low-stop-tuck-mockup-approved.mp4; Fable PLAN OK 1-8): three rests,
/// LOW (grab line + "Where to?" (+ the promotion row when one is active),
/// its bottom 12 pt above the bar top), MIDDLE (today's down stop, every
/// pixel unchanged) and FULL. Between MIDDLE and LOW, Home/Work/Add and
/// the Plan ahead card slide up under "Where to?" 1:1 with the finger,
/// clipped at its bottom edge. One stop per gesture.
void main() {
  // HOME-RECENT: off by default here; the group below runs both.
  final recentWas = HomeRecentPlaces.enabled;
  setUp(() => HomeRecentPlaces.enabled = false);
  tearDown(() => HomeRecentPlaces.enabled = recentWas);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    // The old promotion row on Home's sheet (off in the app since the
    // promotion tab, owner 2026-12-11; kept behind HomePromotionRow).
    HomePromotionRow.enabled = true;
    addTearDown(() => HomePromotionRow.enabled = false);
    SharedPreferences.setMockInitialValues({});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    FindingDriverController.active = null;
    AppScope.instance.promotion.value = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    NativeGlassTabBar.barTop.value = null;
    AppScope.instance.promotion.value = null;
    Home.debugBookLaterAvailable = null;
  });

  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final whereTo = find.byKey(const ValueKey('home-where-to'));
  final row = find.byKey(const ValueKey('home-saved-places-row'));
  // The visible "Where to?" card (its border included).
  final whereCard = find.descendant(
    of: sheet,
    matching: find.byType(WhereToCard),
  );
  final bar = find.byKey(const ValueKey('home-tab-bar-surface'));

  Size size = const Size(393, 852);
  double inset = 34;

  Future<void> frames(WidgetTester t, int n, {int ms = 16}) async {
    for (var i = 0; i < n; i++) {
      await t.pump(Duration(milliseconds: ms));
    }
  }

  Future<void> pumpHome(
    WidgetTester t, {
    Size at = const Size(393, 852),
    double bottom = 34,
    bool simBar = false,
    double text = 1,
    bool reduceMotion = false,
    bool promo = false,
  }) async {
    size = at;
    inset = bottom;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = at;
    t.view.devicePixelRatio = 1;
    t.view.padding = FakeViewPadding(top: bottom > 0 ? 59 : 20, bottom: bottom);
    t.view.viewPadding = FakeViewPadding(
      top: bottom > 0 ? 59 : 20,
      bottom: bottom,
    );
    t.platformDispatcher.textScaleFactorTestValue = text;
    if (reduceMotion) {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
    }
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    if (simBar) {
      NativeGlassTabBar.barTop.value = HomeSheetScroll.barGap(bottom) + 77;
    }
    if (promo) {
      AppScope.instance.promotion.value = const RiderPromotion(
        id: 'promo_low_stop',
        title: 'Low stop promotion',
        percentOff: 30,
        ridesLeft: 2,
        ridesTotal: 3,
      );
    }
    Home.debugBookLaterAvailable = true;
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(t, 10, ms: 100);
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  }

  double barTop() => size.height - HomeSheetScroll.barTopFromBottom(inset);
  double top(WidgetTester t) => t.getRect(sheet).top;

  /// LOW's sheet top: "Where to?" ends 12 pt above the bar top, the sheet
  /// keeping the same gap above "Where to?" as at MIDDLE.
  double lowTop(WidgetTester t, double middleTop, double whereToGap) =>
      barTop() - 12 - t.getRect(whereCard).height - whereToGap;

  Offset grab(WidgetTester t) {
    final r = t.getRect(sheet);
    return Offset(r.left + 30, r.top + 12);
  }

  Future<void> drag(WidgetTester t, double dy, {Offset? from}) async {
    final g = await t.startGesture(from ?? grab(t));
    for (var k = 1; k <= 10; k++) {
      await g.moveBy(Offset(0, dy / 10));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pump(const Duration(milliseconds: 300));
    await g.up();
    await frames(t, 30);
  }

  Future<void> fling(WidgetTester t, double dy, {Offset? from}) async {
    await t.flingFrom(from ?? grab(t), Offset(0, dy), 2000);
    await frames(t, 40);
  }

  /// MIDDLE -> LOW with a flick down; returns LOW's measured top.
  Future<void> toLow(WidgetTester t) => fling(t, 80);

  const sizes = <(Size, double)>[
    (Size(320, 568), 0),
    (Size(375, 667), 0),
    (Size(375, 812), 34),
    (Size(393, 852), 34),
    (Size(402, 874), 34),
  ];

  // a. The stops, on every size, with today's bar and the sim bar.
  // HOME-RECENT: every test below runs with the Recent flag off (today's
  // Home) and on (no recent place), except the old promotion row's (that
  // row is off in the app since the promotion tab; it pairs with today's
  // Home only).
  for (final recentOn in [false, true]) {
    group(recentOn ? 'Recent on' : 'Recent off', () {
      setUp(() => HomeRecentPlaces.enabled = recentOn);
      for (final (s, b) in sizes) {
        for (final sim in [false, true]) {
          testWidgets('a. $s ${sim ? 'sim bar' : 'today\'s bar'}: opens at '
              'MIDDLE (today\'s down stop); a flick down rests at LOW, "Where '
              'to?" bottom = bar top - 12 (±0.6)', (t) async {
            await pumpHome(t, at: s, bottom: b, simBar: sim);
            final middle = top(t);
            final gap = t.getRect(whereCard).top - middle;
            await toLow(t);
            expect(top(t), greaterThan(middle + 20), reason: 'below MIDDLE');
            expect(
              t.getRect(whereCard).bottom,
              closeTo(barTop() - 12, 0.6),
              reason: 'LOW: Where to ends 12 pt above the bar top',
            );
            expect(top(t), closeTo(lowTop(t, middle, gap), 0.6));
            expect(t.takeException(), isNull);
            await done(t);
          });
        }
      }

      // Promo rule (owner + Fable 2026-12-08): the row keeps its place above
      // "Where to?" at all three stops; LOW is taller by that row.
      if (!recentOn) {
        testWidgets(
          'promo: with a promotion LOW = grab + promotion row + Where '
          'to, the row above Where to; without one LOW = grab + Where to',
          (t) async {
            await pumpHome(t);
            await toLow(t);
            final plainTop = top(t);
            expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
            await done(t);
            await pumpHome(t, promo: true);
            await toLow(t);
            expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
            expect(
              top(t),
              lessThan(plainTop - 20),
              reason: 'taller by the row',
            );
            final ticket = find.byType(PromotionTicket);
            expect(ticket, findsOneWidget);
            expect(
              t.getRect(ticket).bottom,
              lessThanOrEqualTo(t.getRect(whereCard).top),
            );
            expect(
              t.getRect(ticket).top,
              greaterThan(top(t)),
              reason: 'in the sheet',
            );
            expect(
              ticket.hitTestable(),
              findsOneWidget,
              reason: 'tappable at LOW',
            );
            await done(t);
            // MIDDLE and FULL: exactly where it is today (relative to the sheet top
            // and to Where to), read at launch (MIDDLE) before any LOW exists.
            await pumpHome(t, promo: true);
            // Home opens at LOW: up to MIDDLE once it stands still.
            await frames(t, 10);
            await toLow(t);
            await fling(t, -80);
            final middleTicket = t.getRect(ticket).top - top(t);
            final middleWhere =
                t.getRect(whereCard).top - t.getRect(ticket).bottom;
            await toLow(t);
            expect(t.getRect(ticket).top - top(t), closeTo(middleTicket, 0.5));
            expect(
              t.getRect(whereCard).top - t.getRect(ticket).bottom,
              closeTo(middleWhere, 0.5),
            );
            await fling(t, -80);
            expect(t.getRect(ticket).top - top(t), closeTo(middleTicket, 0.5));
            await done(t);
          },
        );
      }

      // b. At LOW the row and card are fully hidden, untappable, unread.
      testWidgets(
        'b. at LOW Home/Work/Add and Schedule a ride are clipped, take '
        'no tap and have no Semantics node',
        (t) async {
          final handle = t.ensureSemantics();
          await pumpHome(t);
          await toLow(t);
          expect(
            row.hitTestable(),
            findsNothing,
            reason: 'the row takes no tap',
          );
          expect(
            find.byType(AdvanceBookingCard).hitTestable(),
            findsNothing,
            reason: 'the card takes no tap',
          );
          for (final label in [
            'Home',
            'Set Home',
            'Work',
            'Add',
            'Schedule a ride',
          ]) {
            expect(
              find.descendant(
                of: sheet,
                matching: find.bySemanticsLabel(label),
              ),
              findsNothing,
              reason: '$label read by VoiceOver at LOW',
            );
          }
          final rowRect = t.getRect(row);
          expect(
            rowRect.bottom,
            lessThanOrEqualTo(t.getRect(whereCard).bottom + 0.5),
            reason: 'tucked behind Where to',
          );
          handle.dispose();
          await done(t);
        },
      );

      // c. Halfway LOW-MIDDLE.
      testWidgets(
        'c. halfway MIDDLE -> LOW under the finger: Where to fixed to '
        'the sheet top, the row moved up by half the distance, clipped at '
        'the Where to bottom; a tap on its clipped half does nothing',
        (t) async {
          await pumpHome(t);
          final middle = top(t);
          final whereGap = t.getRect(whereCard).top - middle;
          final rowGap = t.getRect(row).top - middle;
          await toLow(t);
          final low = top(t);
          final d = low - middle;
          expect(d, greaterThan(20));
          await fling(t, -80);
          expect(top(t), closeTo(middle, 0.6), reason: 'LOW up = MIDDLE');
          final g = await t.startGesture(grab(t));
          for (var k = 1; k <= 10; k++) {
            await g.moveBy(Offset(0, d / 20));
            await t.pump(const Duration(milliseconds: 16));
          }
          expect(top(t), closeTo(middle + d / 2, 1.5));
          expect(t.getRect(whereCard).top - top(t), closeTo(whereGap, 0.5));
          expect(t.getRect(row).top - top(t), closeTo(rowGap - d / 2, 1.5));
          final clip = find.byKey(const ValueKey('home-sheet-tuck-clip'));
          expect(clip, findsOneWidget, reason: 'the tuck clip');
          expect(
            t.getRect(clip).top,
            closeTo(t.getRect(whereCard).bottom, 0.6),
          );
          await g.up();
          await frames(t, 30);
          await done(t);
        },
      );

      testWidgets(
        'c/2c. mid-tuck, a tap on the clipped half of Schedule a ride '
        'does nothing; a tap on its visible half opens the Schedule flow',
        (t) async {
          await pumpHome(t);
          final middle = top(t);
          final button = find.descendant(
            of: find.byType(AdvanceBookingCard),
            matching: find.text('Schedule a ride'),
          );
          expect(button, findsOneWidget);
          final b = t.getRect(button);
          final whereBottom = t.getRect(whereCard).bottom;
          await toLow(t);
          final d = top(t) - middle;
          await fling(t, -80);
          expect(top(t), closeTo(middle, 0.6));
          // The row and card stay still on screen while the sheet moves down
          // (1:1 tuck), so the clip edge reaches the button's middle after
          // b.center - whereBottom px.
          final delta = b.center.dy - whereBottom;
          expect(
            delta,
            lessThan(d),
            reason: 'the clip edge crosses the button',
          );
          final g = await t.startGesture(grab(t));
          for (var k = 1; k <= 10; k++) {
            await g.moveBy(Offset(0, delta / 10));
            await t.pump(const Duration(milliseconds: 16));
          }
          final edge = t.getRect(
            find.byKey(const ValueKey('home-sheet-tuck-clip')),
          );
          expect(edge.top, closeTo(b.center.dy, 1.5));
          // The finger holding the sheet owns any second pointer (the drag
          // accepts it), so the card's hit test is read directly: a point hits
          // the card when the card's render box is on its hit path.
          final cardBox = t.renderObject(find.byType(AdvanceBookingCard));
          bool hitsCard(Offset p) => t
              .hitTestOnBinding(p)
              .path
              .any((e) => identical(e.target, cardBox));
          expect(
            hitsCard(Offset(b.center.dx, b.top + 2)),
            isFalse,
            reason: 'the clipped half takes no tap',
          );
          expect(
            hitsCard(Offset(b.center.dx, b.bottom - 2)),
            isTrue,
            reason: 'the visible half still takes the tap',
          );
          await g.up();
          await frames(t, 30);
          await done(t);
        },
      );

      // d. The one-stop table.
      for (final how in ['drag', 'fling']) {
        testWidgets(
          'd. one stop per gesture by $how: MIDDLE down -> LOW, LOW '
          'up -> MIDDLE (never FULL), MIDDLE up -> FULL, FULL down -> MIDDLE',
          (t) async {
            await pumpHome(t);
            final middle = top(t);
            Future<void> go(double dy) =>
                how == 'drag' ? drag(t, dy * 3) : fling(t, dy);
            await go(80);
            final low = top(t);
            expect(low, greaterThan(middle + 20), reason: 'MIDDLE down = LOW');
            await go(-200);
            expect(top(t), closeTo(middle, 0.6), reason: 'LOW up = MIDDLE');
            await go(-80);
            expect(top(t), closeTo(0, 0.6), reason: 'MIDDLE up = FULL');
            await go(80);
            expect(top(t), closeTo(middle, 0.6), reason: 'FULL down = MIDDLE');
            await go(80);
            expect(top(t), closeTo(low, 0.6), reason: 'MIDDLE down = LOW');
            await go(80);
            expect(top(t), closeTo(low, 0.6), reason: 'LOW down stays LOW');
            await done(t);
          },
        );
      }

      testWidgets('d/6. a very fast long flick up from LOW (6000 px/s) ends at '
          'MIDDLE; a very fast long flick down from FULL ends at MIDDLE', (
        t,
      ) async {
        await pumpHome(t);
        final middle = top(t);
        await toLow(t);
        expect(top(t), greaterThan(middle + 20), reason: 'at LOW');
        await t.flingFrom(grab(t), const Offset(0, -400), 6000);
        await frames(t, 60);
        expect(top(t), closeTo(middle, 0.6), reason: 'LOW up = MIDDLE');
        await fling(t, -80);
        expect(top(t), closeTo(0, 0.6), reason: 'at FULL');
        await t.flingFrom(grab(t), const Offset(0, 600), 6000);
        await frames(t, 60);
        expect(top(t), closeTo(middle, 0.6), reason: 'FULL down = MIDDLE');
        await done(t);
      });

      testWidgets(
        'd. a drag started on the bar moves the sheet MIDDLE -> LOW',
        (t) async {
          await pumpHome(t);
          final middle = top(t);
          await fling(t, 80, from: t.getCenter(bar) - const Offset(0, 0));
          expect(top(t), greaterThan(middle + 20));
          expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
          await done(t);
        },
      );

      testWidgets('d/8. a finger catching a sheet gliding LOW -> MIDDLE '
          'releases by the one-stop rule from LOW (MIDDLE, not FULL)', (
        t,
      ) async {
        await pumpHome(t);
        final middle = top(t);
        await toLow(t);
        expect(top(t), greaterThan(middle + 20), reason: 'resting at LOW');
        final lowTop0 = top(t);
        await t.flingFrom(grab(t), const Offset(0, -80), 2000);
        await t.pump(const Duration(milliseconds: 30));
        final g = await t.startGesture(grab(t));
        await t.pump(const Duration(milliseconds: 16));
        final caught = top(t);
        await frames(t, 5);
        expect(top(t), closeTo(caught, 0.5), reason: 'held');
        await g.up();
        await frames(t, 40);
        // The release keeps the one-stop rule from LOW: the nearer of LOW and
        // MIDDLE, never FULL.
        expect(top(t), greaterThan(1), reason: 'never FULL');
        expect(
          [middle, lowTop0].any((y) => (top(t) - y).abs() <= 0.6),
          isTrue,
          reason: 'LOW or MIDDLE: ${top(t)}',
        );
        final nearer = (caught - middle).abs() < (caught - lowTop0).abs()
            ? middle
            : lowTop0;
        expect(top(t), closeTo(nearer, 0.6), reason: 'the nearer stop');
        await done(t);
      });

      // f. Late bar measure at LOW.
      testWidgets('f. a late bar measure at LOW re-seats LOW by the bar-top '
          'difference, never under a finger', (t) async {
        await pumpHome(t);
        final middle = top(t);
        await toLow(t);
        final before = top(t);
        expect(before, greaterThan(middle + 20), reason: 'at LOW');
        final oldBar = HomeSheetScroll.barTopFromBottom(inset);
        final g = await t.startGesture(grab(t));
        await t.pump(const Duration(milliseconds: 16));
        NativeGlassTabBar.barTop.value = HomeSheetScroll.barGap(inset) + 77;
        final rise = HomeSheetScroll.barTopFromBottom(inset) - oldBar;
        expect(rise.abs(), greaterThan(1), reason: 'the bar top changed');
        await frames(t, 5);
        expect(top(t), closeTo(before, 0.6), reason: 'by 0 before the lift');
        await g.up();
        await frames(t, 30);
        expect(
          top(t),
          closeTo(before - rise, 0.6),
          reason: 'by the difference',
        );
        expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
        await done(t);
      });

      // PLAN OK 1: data loading at LOW re-seats LOW, never MIDDLE.
      testWidgets('1. at LOW a promotion arrives and saved places change: the '
          'sheet re-seats to the new LOW, never MIDDLE', (t) async {
        await pumpHome(t);
        final middle = top(t);
        await toLow(t);
        expect(top(t), greaterThan(middle + 20), reason: 'at LOW');
        AppScope.instance.promotion.value = const RiderPromotion(
          id: 'promo_low_arrives',
          title: 'Arrives at LOW',
          percentOff: 30,
          ridesLeft: 1,
          ridesTotal: 1,
        );
        await frames(t, 30);
        expect(find.byType(PromotionTicket), findsOneWidget);
        expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
        await t.runAsync(
          () => AppScope.instance.savedPlaces.save(
            const PlaceShortcut(
              title: 'Gym',
              subtitle: 'Gym street 1',
              kind: 'gym',
            ),
          ),
        );
        await frames(t, 30);
        expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
        expect(top(t), greaterThan(middle + 20), reason: 'never MIDDLE');
        await done(t);
      });

      // PLAN OK 2a: the MIDDLE measure runs only at tuck = 0.
      testWidgets('2a. no down-stop measure at LOW or between LOW and MIDDLE; '
          'MIDDLE after LOW -> MIDDLE = the first MIDDLE', (t) async {
        await pumpHome(t);
        final middle = top(t);
        var away = false;
        final seen = <double>[];
        Home.debugDownMeasure = (px) {
          if (away) seen.add(px);
          return px;
        };
        addTearDown(() => Home.debugDownMeasure = null);
        final g = await t.startGesture(grab(t));
        for (var k = 1; k <= 10; k++) {
          await g.moveBy(const Offset(0, 50));
          await t.pump(const Duration(milliseconds: 16));
          away = top(t) > middle + 1.5;
        }
        await g.up();
        await t.pump();
        await frames(t, 30, ms: 16);
        // At LOW, and Home rebuilt there (a promotion, a text change...).
        expect(top(t), greaterThan(middle + 20), reason: 'at LOW');
        for (var i = 0; i < 5; i++) {
          // ignore: invalid_use_of_protected_member
          t.state(find.byType(Home)).setState(() {});
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(seen, isEmpty, reason: 'measures away from MIDDLE: $seen');
        away = false;
        await fling(t, -80);
        expect(top(t), closeTo(middle, 0.6), reason: 'the first MIDDLE');
        await done(t);
      });

      // g. Map.
      // Owner 2026-12-10: from LOW to MIDDLE the map moves with the sheet,
      // frame by frame (Home.mapFollowsLow); the camera padding stays MIDDLE's
      // at every stop (it used to switch to LOW's after the settle).
      testWidgets('g. the camera never moves (the padded centre stays, at LOW '
          'too), the padding never changes during the drag; the location notice '
          'follows the live sheet top '
          'between LOW and MIDDLE', (t) async {
        // A located rider who panned the map away: the recenter button shows.
        final original = GeolocatorPlatform.instance;
        GeolocatorPlatform.instance = _Gps();
        addTearDown(() => GeolocatorPlatform.instance = original);
        final mapsBefore = GoogleMapsFlutterPlatform.instance;
        final maps = FakeMapsPlatform();
        GoogleMapsFlutterPlatform.instance = maps;
        CustomGoogleMap.debugWaitForMaps = false;
        addTearDown(() {
          GoogleMapsFlutterPlatform.instance = mapsBefore;
          CustomGoogleMap.debugWaitForMaps = null;
        });
        await pumpHome(t);
        await fingerMovesMap(
          t,
          maps,
          const CameraPosition(target: LatLng(59.40, 18.20), zoom: 15),
        );
        await frames(t, 5);
        double pad() => t
            .widget<HomeMapLayer>(
              find.byType(HomeMapLayer, skipOffstage: false),
            )
            .padding
            .bottom;
        // The padded centre, from the map's top: (box + top - bottom) / 2;
        // the box is fixed, so top - bottom is the camera's place.
        double centre() {
          final p = t
              .widget<HomeMapLayer>(
                find.byType(HomeMapLayer, skipOffstage: false),
              )
              .padding;
          return p.top - p.bottom;
        }

        final middlePad = pad();
        final middleCentre = centre();
        final middleTop = top(t);
        final g = await t.startGesture(grab(t));
        for (var k = 1; k <= 10; k++) {
          await g.moveBy(const Offset(0, 6));
          await t.pump(const Duration(milliseconds: 16));
          expect(pad(), middlePad, reason: 'no map jump during a drag');
        }
        final notice = find.byType(HomeLocationNotice, skipOffstage: false);
        expect(notice, findsOneWidget, reason: 'the notice is on Home');
        expect(
          t.widget<HomeLocationNotice>(notice).bottom,
          closeTo(size.height - top(t), 1),
          reason: 'the notice follows the live sheet top',
        );
        final recenter = find.byIcon(Icons.near_me_outlined);
        expect(recenter, findsOneWidget, reason: 'the recenter button shows');
        await g.up();
        await frames(t, 30);
        expect(top(t), closeTo(middleTop, 0.6), reason: 'back at MIDDLE');
        final recenterGap = middleTop - t.getRect(recenter).bottom;
        await toLow(t);
        // Owner 2026-12-08: the Google logo moves to the LOW sheet top (the
        // bottom padding changes), but the camera does not (owner 2026-12-10).
        expect(centre(), closeTo(middleCentre, 0.01), reason: 'no map jump');
        expect(
          top(t) - t.getRect(recenter).bottom,
          closeTo(recenterGap, 0.6),
          reason: 'recenter above the LOW sheet top',
        );
        // From LOW up, held just over halfway (so it settles at MIDDLE,
        // whatever the last decimals): recenter and notice follow the live top.
        final low = top(t);
        final lowPad = pad();
        final h = await t.startGesture(grab(t));
        for (var k = 1; k <= 10; k++) {
          await h.moveBy(Offset(0, -(low - middleTop) / 19));
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(
          top(t) - t.getRect(recenter).bottom,
          closeTo(recenterGap, 1),
          reason: 'recenter follows the live top',
        );
        expect(
          t.widget<HomeLocationNotice>(notice).bottom,
          closeTo(size.height - top(t), 1),
        );
        // The padding changes only once the sheet settles, never in a drag.
        expect(pad(), lowPad, reason: 'no padding change during the drag');
        expect(centre(), closeTo(middleCentre, 0.01), reason: 'no map jump');
        await h.up();
        await frames(t, 30);
        expect(pad(), closeTo(middlePad, 0.6), reason: 'MIDDLE padding');
        // Above MIDDLE: they stop at the MIDDLE position.
        final up = await t.startGesture(grab(t));
        for (var k = 1; k <= 10; k++) {
          await up.moveBy(const Offset(0, -8));
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(
          middleTop - t.getRect(recenter).bottom,
          closeTo(recenterGap, 1),
          reason: 'recenter stops at MIDDLE',
        );
        expect(
          t.widget<HomeLocationNotice>(notice).bottom,
          closeTo(size.height - middleTop, 1),
        );
        await up.up();
        await frames(t, 30);
        await done(t);
      });

      // h. Reduce motion; large text at LOW.
      testWidgets('h. reduce motion: the same LOW, the row fully tucked', (
        t,
      ) async {
        await pumpHome(t, reduceMotion: true);
        await toLow(t);
        expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
        expect(row.hitTestable(), findsNothing);
        await done(t);
      });

      for (final scale in [1.3, 2.0]) {
        for (final (s, b) in const [
          (Size(320, 568), 0.0),
          (Size(393, 852), 34.0),
        ]) {
          testWidgets('h. text x$scale at $s: LOW fits one card, no overflow', (
            t,
          ) async {
            await pumpHome(t, at: s, bottom: b, text: scale);
            final middle = top(t);
            await toLow(t);
            expect(top(t), greaterThan(middle + 10));
            expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
            expect(t.takeException(), isNull);
            await done(t);
          });
        }
      }

      // Fable PLAN OK 4: short-stop phones, MIDDLE = Where to + Home/Work/Add;
      // the tuck distance = that row.
      for (final (s, b) in const [
        (Size(375, 667), 0.0),
        (Size(320, 568), 0.0),
      ]) {
        testWidgets(
          '4. $s short MIDDLE: the tuck distance is the Home/Work/Add '
          'row',
          (t) async {
            await pumpHome(t, at: s, bottom: b);
            final middle = top(t);
            if (!recentOn && s.height == 667) {
              // The lower bar (owner 2026-12-26) leaves room for the whole
              // Plan ahead card under the 65 % cap: no short MIDDLE here.
              expect(s.height - middle, lessThanOrEqualTo(s.height * .65));
              expect(
                t.getRect(find.byType(AdvanceBookingCard)).bottom,
                closeTo(barTop() - 12, 0.6),
              );
              await toLow(t);
              expect(top(t), greaterThan(middle + 10), reason: 'LOW is lower');
              expect(t.getRect(whereCard).bottom, closeTo(barTop() - 12, 0.6));
              await done(t);
              return;
            }
            final rowH = t.getRect(row).height;
            await toLow(t);
            expect(top(t) - middle, closeTo(rowH, 1.5));
            await done(t);
          },
        );
      }

      // i. Flows and tabs from LOW, then back: no half-tucked state.
      for (final flow in ['tab', 'Where to', 'Schedule', 'Home re-tap']) {
        testWidgets('i. $flow from LOW and back: MIDDLE (PLAN OK 1) or the '
            'offset kept (tab), never half tucked', (t) async {
          await pumpHome(t);
          final middle = top(t);
          final rowGap = t.getRect(row).top - middle;
          await toLow(t);
          final low = top(t);
          expect(low, greaterThan(middle + 20));
          switch (flow) {
            case 'tab':
              await t.tap(find.text('Payment').last);
              await frames(t, 40);
              await t.tap(
                find.descendant(of: bar, matching: find.text('Home')),
              );
              await frames(t, 40);
              expect(top(t), closeTo(low, 0.6), reason: 'a tab keeps LOW');
              expect(row.hitTestable(), findsNothing);
            case 'Home re-tap':
              await t.tap(
                find.descendant(of: bar, matching: find.text('Home')),
              );
              await frames(t, 40);
              expect(top(t), closeTo(middle, 0.6));
            case 'Where to':
            case 'Schedule':
              if (flow == 'Where to') {
                await t.tap(whereTo);
              } else {
                // ACTIVITY-TAB (owner 2026-12-08): old bar Schedule tab ->
                // Home's Later button (scheduling stays on Home).
                await t.tap(find.text('Later').last);
              }
              await t.pump();
              await frames(t, 60);
              expect(find.byType(RoutePickerPage), findsOneWidget);
              await moveraNavigatorKey.currentState!.maybePop();
              await t.pump();
              await frames(t, 60);
              expect(top(t), closeTo(middle, 0.6), reason: 'back at MIDDLE');
          }
          if ((top(t) - middle).abs() <= 0.6) {
            expect(t.getRect(row).top - top(t), closeTo(rowGap, 0.5));
            expect(row.hitTestable(), findsOneWidget);
          }
          await done(t);
        });
      }

      testWidgets('MIDDLE stays every pixel as today: the row and card under '
          'Where to, nothing clipped by the tuck', (t) async {
        await pumpHome(t);
        expect(row.hitTestable(), findsOneWidget);
        final w = t.getRect(whereCard);
        expect(t.getRect(row).top, greaterThanOrEqualTo(w.bottom - 0.5));
        final clip = t.renderObject<RenderClipRect>(
          find.byKey(const ValueKey('home-sheet-content-clip')),
        );
        expect(clip.hasSize, isTrue);
        await done(t);
      });
    });
  }
}

class _Gps extends GeolocatorPlatform {
  Position get _p => Position(
    latitude: 59.3293,
    longitude: 18.0686,
    timestamp: DateTime(2026, 12, 8),
    accuracy: 4,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => _p;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _p;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream<Position>.empty();
}
