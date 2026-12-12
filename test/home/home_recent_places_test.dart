// HOME-RECENT (owner 2026-12-12, Fable build order): Home shows the rider's
// recent destinations under "Schedule a ride" (at most 3, newest first) in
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
import 'package:shared_preferences/shared_preferences.dart';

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

  Future<void> pumpHome(WidgetTester tester, {double textScale = 1}) async {
    tester.view.physicalSize = const Size(402, 874);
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

  testWidgets('5 recent: still three rows, the newest three', (tester) async {
    stored(_places);
    await pumpHome(tester);
    expect(row(2), findsOneWidget);
    expect(row(3), findsNothing);
    expect(tester.widget<Text>(name(0)).data, 'Arlanda Airport');
    expect(tester.widget<Text>(name(2)).data, 'Odenplan');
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
    await tester.ensureVisible(section);
    await frames(tester, 5);
    final bar = tester.getRect(
      find.byKey(const ValueKey('home-tab-bar-surface')),
    );
    expect(tester.getRect(row(2)).bottom, lessThanOrEqualTo(bar.top));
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
    await openSelectRide(tester);
    final select = tester.widget<SelectRide>(find.byType(SelectRide));
    expect(
      select.destinationAddress,
      'Arlanda Airport, Terminal 5, Stockholm-Arlanda',
    );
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
}
