import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/quoted_route.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/core/maps/routing_service.dart';
import 'package:movera_rider/core/maps/straight_line.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/shared/styles/route_style.dart';

/// A14 (owner 2026-11-05): the one line a booking map draws for a trip,
/// pickup → every stop in order → destination. Select ride and Finding
/// drivers drew pickup → destination (or straight legs) when the trip had
/// a stop; both now draw this.
typedef TripRouteLine = ({List<LatLng> points, bool approximate});

LatLng _point(RouteStop stop) => LatLng(stop.latitude, stop.longitude);

/// First paint and fallback: straight segments through every stop, never
/// pickup → destination when there are stops.
List<LatLng> straightTripLine(LatLng from, List<RouteStop> stops, LatLng to) =>
    List<LatLng>.unmodifiable([from, ...stops.map(_point), to]);

/// The road line through every stop, one road leg per pair through the
/// shared routing seam ([roadRoutePolylineVia]). [approximate] is true
/// when any leg had no road. Null when routing threw: the caller keeps
/// what it draws.
///
/// v0.18.169 (contract.json#riderTripRouteLine): the order is the trip
/// view's line ([tripLine], `TripProjection.routePolyline` of this very
/// route), then the quote's kept Google line, then the road request. A
/// [tripLine] that does not decode is skipped, never drawn.
Future<TripRouteLine?> roadTripLine({
  required LatLng from,
  required List<RouteStop> stops,
  required LatLng to,
  RoutingService? routing,
  String? tripLine,
}) async {
  if (tripLine != null) {
    final points = decodeGooglePolyline(tripLine);
    if (points != null && points.length >= 2) {
      return (points: List<LatLng>.unmodifiable(points), approximate: false);
    }
  }
  // v0.18.167 (contract.json#googleRouteLine): the Google route the quote
  // was priced on, when the server sent one; no route call, not approximate.
  final quoted = QuotedRoutes.of(straightTripLine(from, stops, to));
  if (quoted != null) return (points: quoted, approximate: false);
  try {
    final road = await roadRoutePolylineVia(
      id: 'route',
      from: from,
      via: stops.map(_point).toList(growable: false),
      to: to,
      color: RiderRouteStyle.color,
      routing: routing,
    );
    if (road.route.points.length < 2) return null;
    return (
      points: List<LatLng>.unmodifiable(road.route.points),
      approximate: road.approximate,
    );
  } catch (_) {
    return null;
  }
}

/// The quote's distance hint via every stop (straight legs summed), so
/// the hint matches the route that is priced and drawn.
int tripStraightMeters(LatLng from, List<RouteStop> stops, LatLng to) {
  final line = straightTripLine(from, stops, to);
  var total = 0;
  for (var i = 1; i < line.length; i++) {
    total += straightLineMeters(line[i - 1], line[i]);
  }
  return total;
}

/// v0.18.169 (contract.json#riderTripRouteLine, review SHOULD 1): the line
/// the booking saved with ride [rideId] (`RideSnapshot.routePolyline`), so
/// a fresh booking opens Finding drivers with it; null otherwise.
Future<String?> savedTripRouteLine(String rideId) async {
  final saved = await RideSnapshotStore.read();
  return saved?.rideId == rideId ? saved?.routePolyline : null;
}

/// PROMOTIONS price (contract 0.18.213): the Movera discount the booking
/// saved with ride [rideId] (the created trip's own discount fare line), in
/// minor units; 0 when the saved ride is another one or has none.
Future<int> savedTripDiscountMinor(String rideId) async {
  final saved = await RideSnapshotStore.read();
  return saved?.rideId == rideId ? saved?.moveraDiscountMinor ?? 0 : 0;
}

/// A ride as the booking saved it.
typedef SavedTrip = RideSnapshot;

/// The ride the booking saved as [rideId]: the one just made, or the live
/// one the server already had. Null when the saved ride is another one.
Future<SavedTrip?> savedTrip(String rideId) async {
  final saved = await RideSnapshotStore.read();
  return saved?.rideId == rideId ? saved : null;
}

/// Whether [trip] is a ride for now with the route and the car class chosen
/// for a booking, its points compared as the booking compares them (about ten
/// metres). One booked for later is another ride.
bool isSavedTripOf(
  SavedTrip trip, {
  required LatLng pickup,
  required LatLng destination,
  required List<RouteStop> stops,
  required String categoryId,
}) {
  bool same(double lat, double lng, LatLng chosen) =>
      (lat * 1e4).round() == (chosen.latitude * 1e4).round() &&
      (lng * 1e4).round() == (chosen.longitude * 1e4).round();
  return trip.scheduledAt == null &&
      same(trip.pickupLat, trip.pickupLng, pickup) &&
      same(trip.destinationLat, trip.destinationLng, destination) &&
      (trip.categoryId == null || trip.categoryId == categoryId) &&
      trip.stops.length == stops.length &&
      stops.indexed.every((chosen) {
        final saved = trip.stops[chosen.$1];
        return same(
          saved.latitude,
          saved.longitude,
          LatLng(chosen.$2.latitude, chosen.$2.longitude),
        );
      });
}
