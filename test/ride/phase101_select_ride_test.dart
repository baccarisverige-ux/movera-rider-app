import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';

import '../fixtures/map_landing.dart';

class _ImmediateQuotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) => Future<RideQuote>.value(
    RideQuote(
      id: 'q-$rideType',
      rideType: rideType,
      totalMinor: 25900,
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'sig',
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> openSelectRide(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selection = RideSelectionController(quotes: _ImmediateQuotes());
    addTearDown(selection.dispose);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('home')),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.selectRide),
        builder: (_) => SelectRide(
          pickupAddress: 'Stockholm Central',
          destinationAddress: 'Odenplan',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3429, 18.0496),
          pickupAlreadyConfirmed: true,
          selection: selection,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  testWidgets('D-006: no price stepper that can only dead-end', (tester) async {
    await openSelectRide(tester);
    final inSelectRide = find.descendant(
      of: find.byType(SelectRide),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Icon &&
            (w.icon == Icons.remove_rounded || w.icon == Icons.add_rounded),
      ),
    );
    expect(inSelectRide, findsNothing);
  });

  testWidgets('N6: the Select ride map stays flat (no tilt with zoom)', (
    tester,
  ) async {
    // Owner screenshot (Select ride, Klockarvägen 37, Södertälje): the fit
    // leaned the camera 67.5° at building level and the route line became a
    // wedge. Select ride reads the route from above; Home keeps the driver
    // app's tilt-with-zoom camera. (Finding and the trip map: their own
    // screen tests.)
    await openSelectRide(tester);
    // The map mounts once the route transition has settled.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final maps = find.descendant(
      of: find.byType(SelectRide),
      matching: find.byType(CustomGoogleMap),
    );
    expect(maps, findsWidgets);
    for (final map in tester.widgetList<CustomGoogleMap>(maps)) {
      expect(map.tiltWithZoom, isFalse);
    }
  });

  test('D-007: the map uses the confirmed pickup, not the constructor one', () {
    final src = File(
      'lib/features/ride_selection/presentation/select_ride.dart',
    ).readAsStringSync();
    // The only read of widget.pickupPosition is seeding _pickupPosition in
    // initState; markers, route, initial camera and fitBounds must all follow
    // _pickupPosition so a re-confirmed pickup is what the rider sees.
    expect(RegExp(r'widget\.pickupPosition').allMatches(src).length, 1);
    expect(src, contains('_pickupPosition = widget.pickupPosition;'));
  });

  group('D-009: the map is visible above the ride sheet', () {
    // Exact-v2 mockup (owner after TestFlight 92, deliberate): fully up, the
    // sheet's top is 4 pt above the safe area's top, so no strip of map is
    // left above it any more (was a 108 pt strip, before that 52).
    test('fully up, the sheet stands under the top box, 62 pt under the '
        'safe area', () {
      const media = MediaQueryData(
        size: Size(390, 844),
        padding: EdgeInsets.only(top: 47),
      );
      final maxSheet = selectRideMaxSheetHeight(media);
      expect(844 - 47 - maxSheet, selectRideFullTopGap);
      // RIDER-CHOOSE-RIDE-V38 (owner mockup v38): 108 (was 52).
      // Exact-v2 mockup (owner after TestFlight 92): was 108.
      // New rider design (owner 2027-01-02), 08b-category-full.png: was -4.
      expect(selectRideFullTopGap, 62);
      expect(maxSheet, 844 - 47 - 62);
      expect(maxSheet, lessThanOrEqualTo(844));
    });

    test('large text still gets the full height it needs', () {
      const media = MediaQueryData(
        size: Size(390, 844),
        textScaler: TextScaler.linear(2),
      );
      expect(selectRideMaxSheetHeight(media), 844);
    });

    test('both pins are framed in the part of the map the sheet leaves', () {
      const pickup = GeoPoint(59.3293, 18.0686);
      const destination = GeoPoint(59.3429, 18.0496);
      final fit = selectRideCameraFit(
        pickup: pickup,
        destination: destination,
        mapWidth: 390,
        mapHeight: 496,
        bottomObstruction: 210,
      );
      // Rider job 3: exact landing, the whole map's view, padding 0.
      expect(fit.padding, 0);
      expect(
        landingProblems(
          fit: fit,
          map: const Size(390, 496),
          free: const Rect.fromLTRB(0, 0, 390, 496 - 210),
          pins: const [pickup, destination],
        ),
        isEmpty,
      );
    });
  });

  group('owner round 4: the camera frames the road and the bubbles', () {
    const pickup = GeoPoint(59.3293, 18.0686);
    const destination = GeoPoint(59.3429, 18.0496);

    test('the road route widens the bounds past the straight line', () {
      const road = [
        pickup,
        GeoPoint(59.3300, 18.0900), // a detour east of both pins
        GeoPoint(59.3500, 18.0600), // and north of the destination
        destination,
      ];
      final fit = selectRideCameraFit(
        pickup: pickup,
        destination: destination,
        mapWidth: 390,
        mapHeight: 496,
        bottomObstruction: 0,
        route: road,
      );
      expect(
        landingProblems(
          fit: fit,
          map: const Size(390, 496),
          free: const Rect.fromLTRB(0, 0, 390, 496),
          pins: road,
          road: road,
        ),
        isEmpty,
      );
    });

    test('the search bar at the top keeps the pins and bubbles below it', () {
      final fit = selectRideCameraFit(
        pickup: pickup,
        destination: destination,
        mapWidth: 390,
        mapHeight: 496,
        bottomObstruction: 0,
        topObstruction: 100,
      );
      expect(
        landingProblems(
          fit: fit,
          map: const Size(390, 496),
          free: const Rect.fromLTRB(0, 100, 390, 496),
          pins: const [pickup, destination],
        ),
        isEmpty,
      );
    });

    test('room is kept for a time bubble beside and above a pin', () {
      // Half of a ~130 px bubble, and the bubble's height above the pin.
      expect(selectRideMarkerRoom.left, greaterThanOrEqualTo(65));
      expect(selectRideMarkerRoom.right, greaterThanOrEqualTo(65));
      expect(selectRideMarkerRoom.top, greaterThanOrEqualTo(80));
    });
  });

  group('R-007: a long route fits above the opened sheet', () {
    test('Stockholm city -> Arlanda keeps the route large in the strip of '
        'map the sheet leaves', () {
      // Live iPhone (390 x 664): map 373 px, sheet over the bottom 160 px,
      // search bar over the top 76 px; only 137 px of map are visible.
      const pickup = GeoPoint(59.3326, 18.0649);
      const arlanda = GeoPoint(59.6498, 17.9238);
      final fit = selectRideCameraFit(
        pickup: pickup,
        destination: arlanda,
        mapWidth: 390,
        mapHeight: 373,
        bottomObstruction: 160,
        topObstruction: 76,
      );
      expect(
        landingProblems(
          fit: fit,
          map: const Size(390, 373),
          free: const Rect.fromLTRB(0, 76, 390, 373 - 160),
          pins: const [pickup, arlanda],
        ),
        isEmpty,
      );
      // Before R-007 the route was a dot (zoom ~6). It now fills the strip
      // the pin room leaves (137 - 80 - 6 = 51 px), never less than 40.
      final tall = (landed[0].dy - landed[1].dy).abs();
      expect(tall, greaterThan(51 - 1));
    });
  });
}
