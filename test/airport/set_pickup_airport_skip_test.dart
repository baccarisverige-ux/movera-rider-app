// Owner 2026-12-15: at an airport PICKUP the terminal is optional. The
// rider may close the terminal screen (the pin stays) or tap "Use current
// location" (Set pickup's My location), and Confirm straight away; there is
// still no 300 m circle at the airport.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import 'airport_search_row_test.dart' show fakeAirports;

/// Where the TEST server geocodes "Arlanda Airport (ARN)".
const _pickup = LatLng(59.6493928, 17.9342942);

/// The rider's phone: at Arlanda, a few hundred metres away.
const _atArn = LatLng(59.6512, 17.9301);

/// The rider's phone in the city, outside every airport.
const _inCity = LatLng(59.3326, 18.0649);

var _gps = _atArn;

class _Gps extends GeolocatorPlatform {
  Position get position => Position(
    latitude: _gps.latitude,
    longitude: _gps.longitude,
    timestamp: DateTime(2026, 12, 15, 12),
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
  }) async => position;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();
}

class _Geocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Arlanda');
}

/// The pin's bubble colour (its first coloured circle).
Color? blackOrNot(WidgetTester tester) {
  for (final box in tester.widgetList<Container>(
    find.descendant(
      of: find.byKey(const ValueKey('set-pickup-pin')),
      matching: find.byType(Container),
    ),
  )) {
    final d = box.decoration;
    if (d is BoxDecoration && d.shape == BoxShape.circle && d.color != null) {
      if (d.color != Colors.white) return d.color;
    }
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GeolocatorPlatform original;
  setUp(() {
    _gps = _atArn;
    AirportPlaceMemory.clear();
    LocationRepository.debugForgetSessionFix();
    original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Gps();
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  Set<Circle> circlesAfterSkip = const {};
  Color? pinColour;

  Future<SetPickupResult?> run(WidgetTester tester, String skipWith) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    SetPickupResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<SetPickupResult>(
                  MaterialPageRoute(
                    builder: (_) => SetPickupPage(
                      initialPosition: _pickup,
                      initialAddress:
                          'Arlanda Airport (ARN), Stockholm-Arlanda, Sverige',
                      destinationAddress: 'Odenplan',
                      destinationPosition: const LatLng(59.3429, 18.0496),
                      ride: const SetPickupRide(
                        rideId: 'movera',
                        name: 'Movera',
                        image: 'movera',
                        seats: 4,
                        etaMin: 5,
                        tripMinutes: 40,
                        pickupMinutes: 5,
                      ),
                      fare: const SetPickupFare(
                        totalKr: 681,
                        currency: 'SEK',
                        quoteId: 'q1',
                        lockMeters: 300,
                      ),
                      payment: const SetPickupPayment(
                        brand: 'cash',
                        name: 'Cash',
                        detail: '',
                      ),
                      brandMark: (_) => const Icon(Icons.credit_card_rounded),
                      onRequote: (_) async => const SetPickupFare(
                        totalKr: 690,
                        currency: 'SEK',
                        quoteId: 'q-pin',
                        lockMeters: 300,
                      ),
                      geocoding: _Geocoder(),
                      airports: fakeAirports(),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    expect(find.text('Use current location'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey(skipWith)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsNothing);
    final map = tester.widget<CustomGoogleMap>(
      find.byKey(const ValueKey('set-pickup-map')),
    );
    circlesAfterSkip = map.circles ?? const <Circle>{};
    pinColour = blackOrNot(tester);
    if (_gps == _atArn || skipWith == 'airport-back') {
      expect(circlesAfterSkip, isEmpty, reason: 'no circle at the airport');
    }
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
    return result;
  }

  testWidgets('closing the terminal screen keeps the pin; Confirm books it', (
    tester,
  ) async {
    final result = await run(tester, 'airport-back');
    expect(result, isNotNull);
    expect(result!.position.latitude, closeTo(_pickup.latitude, 1e-6));
    expect(result.position.longitude, closeTo(_pickup.longitude, 1e-6));
    expect(result.address, isNot(startsWith('ARN · ')));
  });

  testWidgets('"Use current location" moves the pin to the phone; Confirm '
      'books it, priced there', (tester) async {
    final result = await run(tester, 'airport-use-location');
    expect(result, isNotNull);
    expect(result!.position.latitude, closeTo(_gps.latitude, 1e-6));
    expect(result.position.longitude, closeTo(_gps.longitude, 1e-6));
    expect(result.fareQuoteId, 'q-pin');
    expect(result.keptQuote, isFalse);
  });

  testWidgets('"Use current location" OUTSIDE the airport: Set pickup is as '
      'normal again, with the 300 m circle around the phone', (tester) async {
    _gps = _inCity;
    final result = await run(tester, 'airport-use-location');
    expect(circlesAfterSkip, hasLength(1));
    final circle = circlesAfterSkip.single;
    expect(circle.radius, 300);
    expect(circle.center.latitude, closeTo(_inCity.latitude, 1e-6));
    expect(circle.center.longitude, closeTo(_inCity.longitude, 1e-6));
    expect(result!.position.latitude, closeTo(_inCity.latitude, 1e-6));
    expect(result.fareQuoteId, 'q-pin');
  });

  testWidgets('the Set pickup pin is black at the airport and after the '
      'jump', (tester) async {
    await run(tester, 'airport-use-location');
    expect(pinColour, Colors.black);
    _gps = _inCity;
    await run(tester, 'airport-use-location');
    expect(pinColour, Colors.black);
  });

  testWidgets('the Set pickup pin is black at a normal pickup too', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    CustomGoogleMap.debugStandIn = (_) => const SizedBox.expand();
    await tester.pumpWidget(
      MaterialApp(
        home: SetPickupPage(
          initialPosition: _inCity,
          initialAddress: 'Drottninggatan 1, Stockholm',
          destinationAddress: 'Odenplan',
          destinationPosition: const LatLng(59.3429, 18.0496),
          ride: const SetPickupRide(
            rideId: 'movera',
            name: 'Movera',
            image: 'movera',
            seats: 4,
            etaMin: 5,
            tripMinutes: 12,
            pickupMinutes: 5,
          ),
          fare: const SetPickupFare(
            totalKr: 231,
            currency: 'SEK',
            quoteId: 'q1',
            lockMeters: 300,
          ),
          payment: const SetPickupPayment(
            brand: 'cash',
            name: 'Cash',
            detail: '',
          ),
          brandMark: (_) => const Icon(Icons.credit_card_rounded),
          geocoding: _Geocoder(),
          airports: fakeAirports(),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsNothing);
    expect(blackOrNot(tester), Colors.black);
    final map = tester.widget<CustomGoogleMap>(
      find.byKey(const ValueKey('set-pickup-map')),
    );
    expect(map.circles, hasLength(1), reason: 'a normal pickup: the circle');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
  });
}
