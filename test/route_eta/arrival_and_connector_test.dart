// route-eta-2026-12-01 (coordinator: close the rider gaps): the Waiting map
// arrival is the server ETA + the booked trip time, never a local estimate.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_arrival.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 12);
  test('coming to the pickup: pickup ETA + the server trip time', () {
    expect(
      waitingArrivalAt(inTrip: false, seconds: 300, tripSeconds: 900, now: now),
      now.add(const Duration(seconds: 1200)),
    );
  });
  test('no server trip time: no arrival (never a local estimate)', () {
    expect(
      waitingArrivalAt(
        inTrip: false,
        seconds: 300,
        tripSeconds: null,
        now: now,
      ),
      isNull,
    );
  });
  test('on trip: the server ETA only', () {
    expect(
      waitingArrivalAt(inTrip: true, seconds: 420, tripSeconds: 900, now: now),
      now.add(const Duration(seconds: 420)),
    );
  });
  test(
    'the trip read gives the trip time to the hub; a trip drop forgets it',
    () {
      LegRouteHub.offerTripSeconds('t1', 840);
      expect(LegRouteHub.tripSecondsOf('t1'), 840);
      LegRouteHub.dropTrip('t1');
      expect(LegRouteHub.tripSecondsOf('t1'), isNull);
    },
  );

  test('a car up to 300 m off joins the road line with a connector', () {
    const line = [
      LatLng(59.3440, 18.0520),
      LatLng(59.3400, 18.0560),
      LatLng(59.3360, 18.0600),
      LatLng(59.3326, 18.0649),
    ];
    // About 230 m east of the second point.
    final near = cutLineAtCar(line, const GeoPoint(59.3400, 18.0600));
    expect(near!.first, const LatLng(59.3400, 18.0600));
    expect(near.length, greaterThan(2));
    // About 1 km off: the road line from its nearest point, no connector.
    final far = cutLineAtCar(line, const GeoPoint(59.3400, 18.0740));
    expect(far!.first, isNot(const LatLng(59.3400, 18.0740)));
    expect(far.last, const LatLng(59.3326, 18.0649));
  });

  test('review round 2: on trip before the server drop-off ETA, no time', () {
    expect(
      tripArrivalAt(
        status: RideStatus.tripInProgress,
        liveSeconds: null,
        plannedFrom: now,
        pickup: const GeoPoint(59.33, 18.06),
        stops: const [],
        destination: const GeoPoint(59.31, 18.07),
        now: now,
      ),
      isNull,
    );
  });

  test('review round 2: the ETA counts down between events', () {
    const eta = DriverEta(seconds: 61);
    expect(eta.countedDown(1).seconds, 60);
    expect(const DriverEta(seconds: 0).countedDown(1).seconds, 0);
    expect(const DriverEta().countedDown(1).seconds, isNull);
  });

  test('review round 2: a 2-point stored polyline is no leg', () {
    expect(
      LegRoute.tryParse({'target': 'pickup', 'polyline': '_p~iF~ps|U_ulLnnqC'}),
      isNull,
    );
  });
}
