// HOME-RECENT (owner 2026-12-12): Home shows the rider's
// recent destinations under "Schedule a ride" (up to 10, newest first) in
// place of "Your month" + "Start your journey"; nothing at all with none. A
// row starts a booking to that place: with a stored point no lookup, without
// one a single lookup. Written to fail on main (no Recent section) and pass
// with HOME-RECENT. Only keys, texts and the API log are used, so it also
// compiles on main.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_recent_places.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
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
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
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

  final section = find.byKey(const ValueKey('home-recent-places'));
  Finder row(int i) => find.byKey(ValueKey('home-recent-$i'));
  Finder name(int i) => find.byKey(ValueKey('home-recent-name-$i'));

  testWidgets('0 recent: no Recent section, and the old month and journey '
      'sections are gone too', (tester) async {
    stored(const []);
    await pumpHome(tester);
    expect(section, findsNothing);
    expect(find.byType(HomeJourneySection), findsNothing);
    expect(find.text('Recent'), findsNothing);
    await tearDownHome(tester);
  });

  testWidgets('1 recent: one row, named before the first comma', (
    tester,
  ) async {
    stored(const ['Odenplan, Stockholm']);
    await pumpHome(tester);
    expect(section, findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
    expect(row(0), findsOneWidget);
    expect(row(1), findsNothing);
    expect(tester.widget<Text>(name(0)).data, 'Odenplan');
    expect(find.byType(HomeJourneySection), findsNothing);
    await tearDownHome(tester);
  });

  testWidgets('3 recent: three rows, newest first', (tester) async {
    stored(_places.take(3).toList());
    await pumpHome(tester);
    expect(
      [for (var i = 0; i < 3; i++) tester.widget<Text>(name(i)).data],
      ['Arlanda Airport', 'Mall of Scandinavia', 'Odenplan'],
    );
    expect(row(3), findsNothing);
    await tearDownHome(tester);
  });

  testWidgets('5 recent: five rows, newest first (owner: up to ten)', (
    tester,
  ) async {
    stored(_places);
    await pumpHome(tester);
    expect(row(4), findsOneWidget);
    expect(row(5), findsNothing);
    expect(tester.widget<Text>(name(0)).data, 'Arlanda Airport');
    expect(tester.widget<Text>(name(4)).data, 'Hornstull');
    await tearDownHome(tester);
  });

  testWidgets('12 stored: ten rows, the newest ten', (tester) async {
    stored([for (var i = 1; i <= 12; i++) 'Place $i, Stockholm']);
    await pumpHome(tester);
    expect(
      find.byKey(const ValueKey('home-recent-9'), skipOffstage: false),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-recent-10'), skipOffstage: false),
      findsNothing,
    );
    await tearDownHome(tester);
  });

  testWidgets('a long name: two lines at most, then …', (tester) async {
    stored(const [
      'Karolinska Universitetssjukhuset Solna Akutmottagningen Entré A '
          'Eugeniavägen, Solna',
    ]);
    await pumpHome(tester);
    final text = tester.widget<Text>(name(0));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
    final box = tester.renderObject<RenderParagraph>(
      find.descendant(of: name(0), matching: find.byType(RichText)),
    );
    expect(box.didExceedMaxLines, isTrue);
    await tearDownHome(tester);
  });

  testWidgets('text x1.3: no overflow, the section ends above the tab bar', (
    tester,
  ) async {
    stored(_places.take(3).toList());
    await pumpHome(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    final bar = tester.getRect(
      find.byKey(const ValueKey('home-tab-bar-surface')),
    );
    // Owner: only the card scrolls. When the rows do not all fit, they
    // scroll inside their area, which itself ends above the bar.
    final area = find.byKey(const ValueKey('home-recent-list'));
    if (area.evaluate().isNotEmpty) {
      expect(tester.getRect(area).bottom, lessThanOrEqualTo(bar.top));
      await tester.timedDrag(
        area,
        const Offset(0, -400),
        const Duration(milliseconds: 300),
      );
      await frames(tester, 10);
      expect(
        tester.getRect(row(2)).bottom,
        lessThanOrEqualTo(tester.getRect(area).bottom + 1.5),
      );
    } else {
      await tester.ensureVisible(section);
      await frames(tester, 5);
      expect(tester.getRect(row(2)).bottom, lessThanOrEqualTo(bar.top));
    }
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
        await tester.ensureVisible(row(count - 1));
        await frames(tester, 5);
        final bar = tester.getRect(
          find.byKey(const ValueKey('home-tab-bar-surface')),
        );
        expect(
          tester.getRect(row(count - 1)).bottom,
          lessThanOrEqualTo(bar.top),
        );
      } else {
        expect(section, findsNothing);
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
    expect(tester.widget<Text>(name(0)).data, 'Odenplan');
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
    expect(tester.widget<Text>(name(0)).data, 'Gamla stan');
    expect(tester.widget<Text>(name(1)).data, 'Odenplan');
    await tearDownHome(tester);
  });

  // Owner 2026-12-12: up to ten places; ONLY the Recent card scrolls, never
  // the Home page, on every phone and at large text. Fable's checks: the
  // sheet still drags from the list, taps book the right place, the
  // smallest phone has one scroll area at most, a screen reader can scroll
  // the list, and the cap settles.
  final ten = [for (var i = 1; i <= 10; i++) 'Place $i, Street $i, Stockholm'];
  final tenPoints = {
    for (var i = 1; i <= 10; i++)
      'Place $i, Street $i, Stockholm': [59.30 + i / 100, 18.00 + i / 100],
  };
  final list = find.byKey(const ValueKey('home-recent-list'));
  final sheet = find.byKey(const ValueKey('home-sheet-surface'));
  Finder rowAny(int i) => find.byKey(ValueKey('home-recent-$i'));

  ScrollPosition listPosition(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('home-recent-list-scroll')),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  /// The page itself never scrolls: no page scroll view in the sheet.
  void expectPageFixed(WidgetTester tester) {
    expect(
      find.byType(HomeSheetScroll),
      findsNothing,
      reason: 'no page scroll',
    );
    final scrollables = tester
        .stateList<ScrollableState>(
          find.descendant(of: sheet, matching: find.byType(Scrollable)),
        )
        .where((s) => s.axisDirection == AxisDirection.down);
    expect(scrollables.length, lessThanOrEqualTo(1), reason: 'one area');
  }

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
  ]) {
    testWidgets('10 places at $size text x$scale: the list scrolls to row '
        '10, the page does not move', (tester) async {
      stored(ten);
      await pumpHome(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(list, findsOneWidget, reason: 'the card holds the rows');
      expectPageFixed(tester);
      final area = tester.getRect(list);
      final top = tester.getRect(sheet).top;
      // At least three rows show on normal phones at normal text.
      if (size.height > 800 && scale == 1.0) {
        expect(
          tester.getRect(rowAny(2)).bottom,
          lessThanOrEqualTo(area.bottom),
        );
      }
      for (var k = 0; k < 6; k++) {
        await drag(tester, list, -400);
      }
      expect(
        listPosition(tester).pixels,
        closeTo(listPosition(tester).maxScrollExtent, 0.5),
      );
      final last = tester.getRect(rowAny(9));
      expect(last.bottom, closeTo(area.bottom, 1.5), reason: 'row 10 shows');
      expect(
        tester.getRect(sheet).top,
        closeTo(top, 1e-6),
        reason: 'the page stays',
      );
      final after = tester.getRect(list);
      expect(after.top, closeTo(area.top, 1.5), reason: 'the card stays');
      expect(after.bottom, closeTo(area.bottom, 1.5), reason: 'the card stays');
      expectPageFixed(tester);
      await tearDownHome(tester);
    });
  }

  for (final count in const [4, 7, 10]) {
    testWidgets('$count places at 402x874: Plan ahead and "Schedule a ride" '
        'stay whole and tappable above the list', (tester) async {
      stored([for (final p in ten.take(count)) p]);
      await pumpHome(tester);
      final card = tester.getRect(find.byType(AdvanceBookingCard));
      final button = find.text('Schedule a ride').hitTestable();
      expect(button, findsOneWidget, reason: 'nothing covers the button');
      final rows = find.byKey(const ValueKey('home-recent-places'));
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(tester.getRect(rows).top));
      expect(
        tester.getRect(button).bottom,
        lessThanOrEqualTo(card.bottom),
        reason: 'the button is inside the whole card',
      );
      await tester.tap(button);
      await frames(tester, 15);
      expect(
        moveraNavigatorKey.currentState!.canPop(),
        isTrue,
        reason: 'the tap opened Schedule',
      );
      await tearDownHome(tester);
    });
  }

  testWidgets('drag down on a row with the list at its top moves the sheet '
      'down as a drag on Plan ahead does; drag up scrolls the list; past its '
      'end nothing jumps', (tester) async {
    stored(ten);
    await pumpHome(tester);
    final full = tester.getRect(sheet).top;
    // A slow 195 px drag, just past the release threshold here (the
    // midpoint to the down stop at 370: 185 px at 402x874): a drag that lost
    // the ~18 px touch slop would fall short and snap back to full. Held, then
    // released still: where the sheet is while held and where it lands.
    Future<(double, double)> slow(Finder on) async {
      final g = await tester.startGesture(tester.getCenter(on));
      for (var k = 0; k < 15; k++) {
        await g.moveBy(const Offset(0, 13));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 300));
      final held = tester.getRect(sheet).top;
      await g.up();
      await frames(tester, 15);
      return (held, tester.getRect(sheet).top);
    }

    // The reference: the drag on the Plan ahead card.
    final (cardHeld, cardLanded) = await slow(find.byType(AdvanceBookingCard));
    expect(cardHeld - full, closeTo(195, 3), reason: 'follows the finger');
    expect(cardLanded, greaterThan(full + 50), reason: 'lands at down');
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
    expect(tester.getRect(sheet).top, full);
    // (a) the same drag starting on a Recent row, list at its top: the same
    // distance while held (no touch slop lost) and the same landing stop.
    expect(listPosition(tester).pixels, closeTo(0, 1.5));
    final (rowHeld, rowLanded) = await slow(rowAny(0));
    expect(rowHeld, closeTo(cardHeld, 2), reason: 'same distance held');
    expect(rowLanded, closeTo(cardLanded, 1), reason: 'same stop');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Toggle home panel').first);
    await frames(tester, 15);
    // (b) drag up on the rows scrolls the list; the sheet stays at full.
    await drag(tester, rowAny(1), -120);
    expect(listPosition(tester).pixels, greaterThan(50));
    expect(tester.getRect(sheet).top, full);
    // (c) at its end, more drags up change nothing and throw nothing.
    for (var k = 0; k < 6; k++) {
      await drag(tester, list, -400);
    }
    final end = listPosition(tester).pixels;
    expect(end, closeTo(listPosition(tester).maxScrollExtent, 0.5));
    await drag(tester, list, -400);
    expect(listPosition(tester).pixels, closeTo(end, 0.5));
    expect(tester.getRect(sheet).top, full);
    expect(tester.takeException(), isNull);
    await tearDownHome(tester);
  });

  testWidgets('a soft fade at the list\'s bottom while more rows are below; '
      'gone at the end', (tester) async {
    stored(ten);
    await pumpHome(tester, size: const Size(375, 667));
    double fade() => tester
        .widget<AnimatedOpacity>(
          find.byKey(const ValueKey('home-recent-list-fade')),
        )
        .opacity;
    expect(fade(), 1);
    for (var k = 0; k < 6; k++) {
      await drag(tester, list, -400);
    }
    expect(fade(), 0);
    await tearDownHome(tester);
  });

  testWidgets('at the down stop a drag up on the list moves the sheet up '
      'first; the list does not scroll there', (tester) async {
    stored(ten);
    await pumpHome(tester);
    final full = tester.getRect(sheet).top;
    await drag(tester, find.byType(AdvanceBookingCard), 250);
    final down = tester.getRect(sheet).top;
    expect(down, greaterThan(full + 100));
    final visibleRow = rowAny(0).hitTestable();
    if (visibleRow.evaluate().isNotEmpty) {
      await drag(tester, visibleRow, -300);
      expect(tester.getRect(sheet).top, lessThan(down - 50));
      expect(listPosition(tester).pixels, closeTo(0, 1.5));
    }
    await tearDownHome(tester);
  });

  testWidgets('taps book the right place: row 2 while capped, row 10 after '
      'scrolling to it', (tester) async {
    stored(ten, points: tenPoints);
    await pumpHome(tester);
    expect(list, findsOneWidget);
    await tester.tap(rowAny(1));
    await openSelectRide(tester);
    expect(
      tester.widget<SelectRide>(find.byType(SelectRide)).destinationAddress,
      ten[1],
    );
    await tearDownHome(tester);

    stored(ten, points: tenPoints);
    await pumpHome(tester);
    for (var k = 0; k < 6; k++) {
      await drag(tester, list, -400);
    }
    await tester.tap(rowAny(9));
    await openSelectRide(tester);
    final select = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(select.destinationAddress, ten[9]);
    expect(select.destinationPosition.latitude, closeTo(59.40, 1e-6));
    await tearDownHome(tester);
  });

  for (final (scale, extras) in const [
    (1.0, false),
    (1.0, true),
    (1.3, true),
  ]) {
    testWidgets('320x568 text x$scale${extras ? ' promotion + banner' : ''}: '
        'never two scroll areas at once', (tester) async {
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
      await pumpHome(tester, size: const Size(320, 568), textScale: scale);
      expect(tester.takeException(), isNull);
      final scrollables = tester
          .stateList<ScrollableState>(
            find.descendant(of: sheet, matching: find.byType(Scrollable)),
          )
          .where((s) => s.axisDirection == AxisDirection.down);
      expect(scrollables.length, lessThanOrEqualTo(1));
      // ignore: avoid_print
      print(
        'SMALLEST 320x568 x$scale extras=$extras: '
        '${list.evaluate().isNotEmpty ? 'list scrolls' : 'page scrolls'}',
      );
      await tearDownHome(tester);
    });
  }

  testWidgets('a screen reader can scroll the capped list at 375x667', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    stored(ten);
    await pumpHome(tester, size: const Size(375, 667));
    expect(list, findsOneWidget);
    // The list's own scroll node: it offers "scroll forward" and holds
    // the rows still out of view (row 10 included), so a screen reader
    // reaches them.
    SemanticsNode? scroller;
    void walk(SemanticsNode n) {
      final data = n.getSemanticsData();
      if (data.hasAction(SemanticsAction.scrollUp) &&
          (data.scrollExtentMax ?? 0) > 0) {
        var holdsLast = false;
        n.visitChildren((c) {
          if (c.getSemanticsData().label.startsWith('Place 10')) {
            holdsLast = true;
          }
          return true;
        });
        if (holdsLast) scroller = n;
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
    expect(scroller, isNotNull, reason: 'scroll forward reaches row 10');
    // The 44 x 44 / label / contrast audit of the capped list runs in
    // test/a11y/audit_fix_tap_targets_test.dart (its padded app theme).
    semantics.dispose();
    await tearDownHome(tester);
  });

  testWidgets('the cap settles: after open, a banner coming and going, and '
      'text 1.0 -> 1.3 -> 1.0', (tester) async {
    stored(ten);
    HomeRecentPlaces.debugCapChanges = 0;
    await pumpHome(tester, size: const Size(375, 667));
    await frames(tester, 20);
    final first = tester.getRect(list).height;
    expect(HomeRecentPlaces.debugCapChanges, lessThanOrEqualTo(3));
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
    AppScope.instance.content.debugSetContent(
      RiderContent.fromJson({'items': <Object>[]})!,
    );
    await frames(tester, 20);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await frames(tester, 20);
    expect(list, findsOneWidget, reason: 'large text: still the list only');
    expectPageFixed(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
    await frames(tester, 20);
    expect(tester.getRect(list).height, closeTo(first, 1), reason: 'back');
    expect(
      HomeRecentPlaces.debugCapChanges,
      lessThanOrEqualTo(12),
      reason: 'a few changes per event, no loop',
    );
    final before = HomeRecentPlaces.debugCapChanges;
    await frames(tester, 30);
    expect(HomeRecentPlaces.debugCapChanges, before, reason: 'settled');
    await tearDownHome(tester);
  });
}
