// HOME-RECENT (owner 2026-12-12): Home shows the rider's
// recent destinations under "Schedule a ride" (up to 10, newest first) in
// place of "Your month" + "Start your journey"; nothing at all with none. A
// row starts a booking to that place: with a stored point no lookup, without
// one a single lookup. Written to fail on main (no Recent section) and pass
// with HOME-RECENT. Only keys, texts and the API log are used, so it also
// compiles on main. Since the new rider design (2027-01-02): the two newest,
// in the address card under the chosen place.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_place_tabs.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../airport/airport_step.dart';

/// The platform side of Home's LocationRepository: location allowed, a fix
/// at [lat]/[lng], and a live stream the test moves by hand.
class _FakeGeolocator extends GeolocatorPlatform {
  _FakeGeolocator(this.lat, this.lng);

  double lat;
  double lng;
  int currentPositionCalls = 0;
  final StreamController<Position> live = StreamController.broadcast();

  /// Fix timestamps advance a second per fix, as a walking rider's would.
  DateTime clock = DateTime(2026, 10, 1, 12);

  Position get position => Position(
    latitude: lat,
    longitude: lng,
    timestamp: clock,
    accuracy: 4,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  void moveTo(double newLat, double newLng) {
    lat = newLat;
    lng = newLng;
    clock = clock.add(const Duration(seconds: 1));
    live.add(position);
  }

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
  }) async => null;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    currentPositionCalls += 1;
    return position;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      live.stream;
}

const _places = [
  'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
  'Mall of Scandinavia, Stjärntorget 2, Solna',
  'Odenplan, Stockholm',
  'Gamla stan, Stockholm',
  'Hornstull, Stockholm',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late _FakeGeolocator gps;
  late GeolocatorPlatform original;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
    original = GeolocatorPlatform.instance;
    gps = _FakeGeolocator(59.3293, 18.0686);
    GeolocatorPlatform.instance = gps;
  });
  tearDown(() {
    GeolocatorPlatform.instance = original;
    gps.live.close();
  });

  Future<void> frames(WidgetTester tester, int count, {int ms = 100}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(Duration(milliseconds: ms));
    }
  }

  // The API log names every geocode request (/api/v1/locations/geocode).
  final geocodes = <String>[];
  DebugPrintCallback? printing;
  void watchGeocodes() {
    geocodes.clear();
    final previous = printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null && message.contains('/api/v1/locations/geocode')) {
        geocodes.add(message);
      }
      previous(message, wrapWidth: wrapWidth);
    };
  }

  void stopWatching() {
    final previous = printing;
    if (previous != null) debugPrint = previous;
    printing = null;
  }

  void stored(
    List<String> recent, {
    Map<String, List<double>> points = const {},
  }) {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'movera_recent_addresses': recent,
      if (points.isNotEmpty) 'movera_recent_points_v1': jsonEncode(points),
    });
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    double textScale = 1,
    Size size = const Size(402, 874),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          // The app's own (the pull at a page's end).
          scrollBehavior: const MoveraScrollBehavior(),
          home: const Home(),
        ),
      ),
    );
    await frames(tester, 10);
    // The stored places are read on a real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await frames(tester, 5);
    // The sheet open: the section is under the Plan ahead card.
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
  }

  Future<void> tearDownHome(WidgetTester tester) async {
    stopWatching();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    debugDefaultTargetPlatformOverride = null;
  }

  Finder row(int i) => find.byKey(ValueKey('home-recent-$i'));

  final place = find.byKey(const ValueKey('home-address-place'));
  Finder words(int i) => find.descendant(
    of: row(i),
    matching: find.byType(Text, skipOffstage: false),
  );
  String name(WidgetTester t, int i) => t.widget<Text>(words(i).first).data!;

  testWidgets('0 recent: the card holds the chosen place only, and the old '
      'month and journey sections are gone too', (tester) async {
    stored(const []);
    await pumpHome(tester);
    expect(place, findsOneWidget);
    expect(row(0), findsNothing);
    expect(find.byType(HomeJourneySection), findsNothing);
    await tearDownHome(tester);
  });

  testWidgets('1 recent: one row, named before the first comma', (
    tester,
  ) async {
    stored(const ['Odenplan, Stockholm']);
    await pumpHome(tester);
    expect(place, findsOneWidget);
    expect(row(0), findsOneWidget);
    expect(row(1), findsNothing);
    expect(name(tester, 0), 'Odenplan');
    expect(find.byType(HomeJourneySection), findsNothing);
    await tearDownHome(tester);
  });

  // New rider design (2027-01-02): the place and the TWO newest recents
  // (before: up to ten, in a list of their own). The search page still
  // lists them all.
  for (final (title, all) in [
    ('3 recent', _places.take(3).toList()),
    ('5 recent', _places),
  ]) {
    testWidgets('$title: the two newest, newest first', (tester) async {
      stored(all);
      await pumpHome(tester);
      expect(
        [for (var i = 0; i < 2; i++) name(tester, i)],
        ['Arlanda Airport', 'Mall of Scandinavia'],
      );
      expect(row(2), findsNothing);
      await tearDownHome(tester);
    });
  }

  testWidgets('12 stored: the newest two', (tester) async {
    stored([for (var i = 1; i <= 12; i++) 'Place $i, Stockholm']);
    await pumpHome(tester);
    expect(
      [for (var i = 0; i < 2; i++) name(tester, i)],
      ['Place 1', 'Place 2'],
    );
    expect(
      find.byKey(const ValueKey('home-recent-2'), skipOffstage: false),
      findsNothing,
    );
    await tearDownHome(tester);
  });

  testWidgets('a long name: one line, then …; read whole by a screen '
      'reader', (tester) async {
    final semantics = tester.ensureSemantics();
    const long =
        'Karolinska Universitetssjukhuset Solna Akutmottagningen Entré A '
        'Eugeniavägen';
    stored(const ['$long, Solna']);
    await pumpHome(tester);
    final text = tester.widget<Text>(words(0).first);
    expect(text.maxLines, 1);
    expect(text.overflow, TextOverflow.ellipsis);
    final box = tester.renderObject<RenderParagraph>(
      find.descendant(of: words(0).first, matching: find.byType(RichText)),
    );
    expect(box.didExceedMaxLines, isTrue);
    expect(find.bySemanticsLabel('$long, Solna'), findsOneWidget);
    semantics.dispose();
    await tearDownHome(tester);
  });

  testWidgets('text x1.3: no overflow, the rows end above the tab bar', (
    tester,
  ) async {
    stored(_places.take(3).toList());
    await pumpHome(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    final bar = tester.getRect(
      find.byKey(const ValueKey('home-tab-bar-surface')),
    );
    expect(tester.getRect(row(1)).bottom, lessThanOrEqualTo(bar.top));
    await tearDownHome(tester);
  });

  for (final count in [0, 3]) {
    testWidgets('flag on, $count recent: the sheet still drags to the top and '
        'back down with no layout error', (tester) async {
      stored(_places.take(count).toList());
      await pumpHome(tester);
      final handle = find.bySemanticsLabel('Toggle home panel').first;
      Future<void> drag(double dy) async {
        await tester.timedDrag(
          handle,
          Offset(0, dy),
          const Duration(milliseconds: 300),
          warnIfMissed: false,
        );
        await frames(tester, 15);
      }

      for (var d = 0; d < 3; d++) {
        await drag(-900);
      }
      expect(tester.takeException(), isNull);
      if (count > 0) {
        await tester.ensureVisible(row(math.min(count, 2) - 1));
        await frames(tester, 5);
        final bar = tester.getRect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
        );
        expect(
          tester.getRect(row(math.min(count, 2) - 1)).bottom,
          lessThanOrEqualTo(bar.top),
        );
      } else {
        expect(row(0), findsNothing);
      }
      for (var d = 0; d < 3; d++) {
        await drag(900);
      }
      expect(tester.takeException(), isNull);
      await tearDownHome(tester);
    });
  }

  Future<void> openSelectRide(WidgetTester tester) async {
    for (var i = 0; i < 60 && find.byType(SelectRide).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a tap on a row with a stored point opens the booking to that '
      'place, with no geocode', (tester) async {
    stored(
      const ['Arlanda Airport, Terminal 5, Stockholm-Arlanda'],
      points: const {
        'Arlanda Airport, Terminal 5, Stockholm-Arlanda': [59.6498, 17.9238],
      },
    );
    await pumpHome(tester);
    watchGeocodes();
    await tester.tap(row(0));
    // AIRPORT-TERMINAL (#804, Bug 1): a Recent at an enabled airport asks
    // for the terminal first; the stored point opens it at the nearest
    // terminal (Terminal 5), and the booking goes to that terminal.
    await pickAirportTerminal(tester);
    await openSelectRide(tester);
    final select = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(select.destinationAddress, 'ARN · Terminal 5, Stockholm Arlanda');
    expect(select.destinationPosition.latitude, closeTo(59.6498, 1e-6));
    expect(geocodes, isEmpty, reason: 'the stored point is used');
    await tearDownHome(tester);
  });

  testWidgets('a tap on a row without a point: one geocode, then the '
      'booking', (tester) async {
    stored(const ['Stockholm Central, Centralplan 15, Stockholm']);
    await pumpHome(tester);
    watchGeocodes();
    await tester.tap(row(0));
    await openSelectRide(tester);
    expect(find.byType(SelectRide), findsOneWidget);
    expect(geocodes, hasLength(1));
    await tearDownHome(tester);
  });

  testWidgets('a place saved after a finished ride shows on top, without '
      'restarting the app', (tester) async {
    stored(const ['Odenplan, Stockholm']);
    await pumpHome(tester);
    expect(name(tester, 0), 'Odenplan');
    // What the booking flow stores when a ride to a new place is done.
    await tester.runAsync(() async {
      final store = HomeAddressRepository();
      final saved = await store.load();
      await store.save(
        HomeAddressSnapshot(
          home: saved.home,
          work: saved.work,
          recent: ['Gamla stan, Stockholm', ...saved.recent],
          recentPoints: saved.recentPoints,
          places: saved.places,
          categories: saved.categories,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await frames(tester, 5);
    expect(name(tester, 0), 'Gamla stan');
    expect(name(tester, 1), 'Odenplan');
    await tearDownHome(tester);
  });

  // New rider design (2027-01-02): Home's page is one. At full it scrolls
  // as a whole under the top row (before: only the Recent card scrolled);
  // never two scroll areas; taps book the right place; a screen reader can
  // scroll it.
  final ten = [for (var i = 1; i <= 10; i++) 'Place $i, Street $i, Stockholm'];
  final tenPoints = {
    for (var i = 1; i <= 10; i++)
      'Place $i, Street $i, Stockholm': [59.30 + i / 100, 18.00 + i / 100],
  };
  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  final last = find.byKey(const ValueKey('home-ride-electric'));

  List<ScrollableState> areas(WidgetTester tester) => tester
      .stateList<ScrollableState>(
        find.descendant(of: sheet, matching: find.byType(Scrollable)),
      )
      .where((s) => s.axisDirection == AxisDirection.down)
      .toList();

  Future<void> drag(WidgetTester tester, Finder on, double dy) async {
    await tester.timedDrag(
      on,
      Offset(0, dy),
      const Duration(milliseconds: 300),
      warnIfMissed: false,
    );
    await frames(tester, 12);
  }

  for (final (size, scale) in const [
    (Size(402, 874), 1.0),
    (Size(375, 667), 1.0),
    (Size(402, 874), 1.3),
    (Size(375, 667), 1.3),
    (Size(320, 568), 1.0),
    (Size(320, 568), 1.3),
  ]) {
    for (final extras in const [false, true]) {
      testWidgets('10 places at $size text x$scale'
          '${extras ? ', promotion' : ''}: the page scrolls to its last card, '
          'the sheet and the top row stay, never two scroll areas', (
        tester,
      ) async {
        stored(ten);
        if (extras) {
          AppScope.instance.promotion.value = const RiderPromotion(
            id: 'promo-1',
            title: 'Welcome',
            percentOff: 20,
            ridesLeft: 3,
            ridesTotal: 3,
          );
          addTearDown(() => AppScope.instance.promotion.value = null);
        }
        await pumpHome(tester, size: size, textScale: scale);
        expect(tester.takeException(), isNull);
        final bar = tester.getRect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
        );
        final top = tester.getRect(sheet).top;
        final topRow = tester.getRect(find.byType(HomePlaceTabs));
        expect(areas(tester), hasLength(1));
        for (var k = 0; k < 6; k++) {
          await tester.dragFrom(
            Offset(size.width / 2, size.height * .6),
            const Offset(0, -300),
          );
          await frames(tester, 12);
        }
        final page = areas(tester).single.position;
        expect(page.pixels, closeTo(page.maxScrollExtent, 0.5));
        expect(tester.getRect(last).bottom, lessThan(bar.top));
        expect(tester.getRect(sheet).top, closeTo(top, 1e-6));
        expect(tester.getRect(find.byType(HomePlaceTabs)), topRow);
        expect(tester.takeException(), isNull);
        await tearDownHome(tester);
      });
    }
  }

  testWidgets('"Later" (Schedule a ride) stays whole and tappable over the '
      'recents, however many are stored', (tester) async {
    for (final count in const [4, 7, 10]) {
      stored(ten.take(count).toList());
      await pumpHome(tester);
      final later = find
          .byKey(const ValueKey('home-schedule-later'))
          .hitTestable();
      expect(later, findsOneWidget, reason: 'nothing covers it');
      expect(
        tester.getRect(later).bottom,
        lessThanOrEqualTo(tester.getRect(place).top),
      );
      await tester.tap(later);
      await frames(tester, 15);
      expect(
        moveraNavigatorKey.currentState!.canPop(),
        isTrue,
        reason: 'the tap opened Schedule',
      );
      await tearDownHome(tester);
    }
  });

  testWidgets('drag down on a row with the page at its start moves the sheet '
      'down as a drag on "Where to?" does; drag up scrolls the page; past its '
      'end nothing jumps', (tester) async {
    stored(ten);
    await pumpHome(tester);
    final full = tester.getRect(sheet).top;
    Future<double> slow(Finder on) async {
      final g = await tester.startGesture(tester.getCenter(on));
      for (var k = 0; k < 15; k++) {
        await g.moveBy(const Offset(0, 18));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 300));
      final held = tester.getRect(sheet).top;
      await g.up();
      await frames(tester, 15);
      return held;
    }

    final cardHeld = await slow(find.byKey(const ValueKey('home-where-to')));
    final landed = tester.getRect(sheet).top;
    // The page scrolls at full now, so the sheet starts after the touch's
    // own first step (this coarse drag: two steps of 18).
    expect(cardHeld - full, closeTo(270, 37), reason: 'follows the finger');
    expect(landed, greaterThan(full + 50), reason: 'lands at down');
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
    expect(tester.getRect(sheet).top, full);
    final rowHeld = await slow(row(0));
    expect(rowHeld, closeTo(cardHeld, 2), reason: 'same distance held');
    expect(tester.getRect(sheet).top, closeTo(landed, 1), reason: 'same stop');
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
    await drag(tester, row(1), -120);
    expect(areas(tester).single.position.pixels, greaterThan(50));
    expect(tester.getRect(sheet).top, full);
    for (var k = 0; k < 6; k++) {
      await tester.dragFrom(const Offset(200, 520), const Offset(0, -400));
      await frames(tester, 12);
    }
    final page = areas(tester).single.position;
    final end = page.pixels;
    expect(end, closeTo(page.maxScrollExtent, 0.5));
    await tester.dragFrom(const Offset(200, 520), const Offset(0, -400));
    await frames(tester, 12);
    expect(page.pixels, closeTo(end, 0.5));
    expect(tester.getRect(sheet).top, full);
    expect(tester.takeException(), isNull);
    await tearDownHome(tester);
  });

  testWidgets('a scrolled page keeps its place when the sheet is pulled up or '
      'down a little by its top row and let go', (tester) async {
    stored(ten);
    await pumpHome(tester);
    await drag(tester, row(1), -120);
    final page = areas(tester).single.position.pixels;
    expect(page, greaterThan(50));
    final at = tester.getRect(row(0)).top;
    final topRow = find.byKey(const ValueKey('home-place-tab-home'));
    for (final way in const [-60.0, 40.0]) {
      final g = await tester.startGesture(tester.getCenter(topRow));
      for (var k = 0; k < 10; k++) {
        await g.moveBy(Offset(0, way / 10));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      for (var k = 0; k < 60; k++) {
        await tester.pump(const Duration(milliseconds: 16));
        final sheetTop = tester.getRect(sheet).top;
        expect(
          tester.getRect(row(0)).top - sheetTop,
          closeTo(at, 30),
          reason: '$way, frame $k: no jump',
        );
      }
      expect(tester.getRect(sheet).top, 0);
      expect(areas(tester).single.position.pixels, closeTo(page, 1));
      expect(tester.getRect(row(0)).top, closeTo(at, 1));
    }
    await tearDownHome(tester);
  });

  testWidgets('at the down stop a drag up on a row moves the sheet up; the '
      'page does not scroll there', (tester) async {
    stored(ten);
    await pumpHome(tester);
    final full = tester.getRect(sheet).top;
    await drag(tester, find.byKey(const ValueKey('home-where-to')), 300);
    final down = tester.getRect(sheet).top;
    expect(down, greaterThan(full + 100));
    expect(areas(tester), isEmpty);
    final first = tester.getRect(row(0)).top - down;
    await drag(tester, row(0).hitTestable(), -300);
    expect(tester.getRect(sheet).top, lessThan(down - 50));
    expect(areas(tester).single.position.pixels, closeTo(0, 1.5));
    expect(tester.getRect(row(0)).top - full, greaterThan(first - 1));
    await tearDownHome(tester);
  });

  testWidgets('taps book the right place: row 1 and row 2', (tester) async {
    for (final i in [0, 1]) {
      stored(ten, points: tenPoints);
      await pumpHome(tester);
      await tester.tap(row(i));
      await openSelectRide(tester);
      final select = tester.widget<SelectRide>(find.byType(SelectRide));
      expect(select.destinationAddress, ten[i]);
      expect(
        select.destinationPosition.latitude,
        closeTo(59.31 + i / 100, 1e-6),
      );
      await tearDownHome(tester);
    }
  });

  testWidgets('a screen reader can scroll the page at 375x667', (tester) async {
    final semantics = tester.ensureSemantics();
    stored(ten);
    await pumpHome(tester, size: const Size(375, 667));
    var scrolls = 0;
    void walk(SemanticsNode n) {
      final data = n.getSemanticsData();
      if (data.hasAction(SemanticsAction.scrollUp) &&
          (data.scrollExtentMax ?? 0) > 0) {
        scrolls++;
      }
      n.visitChildren((c) {
        walk(c);
        return true;
      });
    }

    walk(
      tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode ??
          tester.getSemantics(find.byType(Home)).owner!.rootSemanticsNode!,
    );
    expect(scrolls, greaterThan(0), reason: 'scroll forward is offered');
    semantics.dispose();
    await tearDownHome(tester);
  });

  testWidgets('the page settles: after open, a banner coming and going, and '
      'text 1.0 -> 1.3 -> 1.0', (tester) async {
    stored(ten);
    await pumpHome(tester, size: const Size(375, 667));
    await frames(tester, 20);
    final first = tester.getRect(row(0));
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
    await frames(tester, 20);
    expect(tester.getRect(row(0)), first, reason: 'the banner comes below');
    AppScope.instance.content.debugSetContent(
      RiderContent.fromJson({'items': <Object>[]})!,
    );
    await frames(tester, 20);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await frames(tester, 20);
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
    await frames(tester, 20);
    expect(tester.getRect(row(0)).height, closeTo(first.height, 1));
    expect(tester.getRect(row(0)).top, closeTo(first.top, 1));
    await tearDownHome(tester);
  });
}
