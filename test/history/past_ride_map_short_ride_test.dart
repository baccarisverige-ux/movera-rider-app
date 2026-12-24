import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';

/// L-RIDES-CARD-MAP-TOO-CLOSE (owner's screenshot 2026-12-23, ride of 21
/// December, 3,00 kr): Activity > Completed, a very short ride (the same
/// address at both ends) had a small map zoomed in so far that it showed
/// only one grey band. The map fits a box with no size, so the box needs a
/// lowest size: about half a kilometre, a few streets around the pin.
void main() {
  late GoogleMapsFlutterPlatform previous;
  late FakeMapsPlatform maps;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    previous = GoogleMapsFlutterPlatform.instance;
    maps = FakeMapsPlatform();
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
  });

  tearDown(() {
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
    PastRideRouteMap.debugLive = null;
  });

  testWidgets('a ride with the same address at both ends keeps a street '
      'view, not one grey band', (tester) async {
    const here = GeoPoint(59.3430, 18.0490);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PastRideRouteMap(
            tripId: 'trip_short',
            pickup: const ReservationPlace(
              label: 'Odenplan',
              lat: 59.3430,
              lng: 18.0490,
            ),
            destination: const ReservationPlace(
              label: 'Odenplan',
              lat: 59.3430,
              lng: 18.0490,
            ),
            loader: (_) async => const TripPath(
              source: TripPathSource.driven,
              points: [here, here],
              pickup: here,
              dropoff: here,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fits = [
      for (final c in maps.cameraUpdates)
        if ((c.update.toJson() as List).first == 'newLatLngBounds')
          (c.update.toJson() as List)[1] as List,
    ];
    expect(fits, isNotEmpty, reason: 'the map fits the ride once');
    for (final box in fits) {
      final sw = box[0] as List, ne = box[1] as List;
      final lat = (ne[0] as num) - (sw[0] as num);
      final lng = (ne[1] as num) - (sw[1] as num);
      // Fails on main: the box is 0 x 0, so the map zooms in to its end.
      expect(lat, greaterThanOrEqualTo(0.004), reason: 'north-south');
      expect(lng, greaterThanOrEqualTo(0.004), reason: 'east-west');
      // The pin stays in the middle.
      expect(((ne[0] as num) + (sw[0] as num)) / 2, closeTo(59.3430, 1e-9));
      expect(((ne[1] as num) + (sw[1] as num)) / 2, closeTo(18.0490, 1e-9));
    }
  });
}
