// route-eta-2026-12-01 (coordinator: close the rider gaps): the Waiting map
// arrival is the server ETA + the booked trip time, never a local estimate.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_arrival.dart';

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
}
