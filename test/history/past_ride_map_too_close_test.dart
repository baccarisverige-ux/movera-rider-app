import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';

/// L-RIDES-CARD-MAP-TOO-CLOSE (owner's screenshot 2026-12-23, a ride of
/// 3,00 kr with the same address at both ends): the small map of a very
/// short ride was zoomed in so far that it showed only one grey band.
/// The box the map is fitted to is never narrower than the one the first
/// camera already allows (zoom 16, pastRideFitZoom); a longer ride keeps
/// its own box.
void main() {
  // The width of the box zoom 16 shows: 360 / 2^17 degrees.
  final zoom16 = 360 / math.pow(2, 17);
  double span(List<GeoPoint> points) {
    final b = pastRideBounds(points);
    return math.min(
      b.northeast.latitude - b.southwest.latitude,
      b.northeast.longitude - b.southwest.longitude,
    );
  }

  test('the same address at both ends: a box of at least zoom 16', () {
    const here = GeoPoint(59.3293, 18.0686);
    expect(span([here, here]), greaterThanOrEqualTo(zoom16 - 1e-12));
    expect(pastRideFitZoom(pastRideBounds([here, here])), 16);
  });

  test('a ride of a few metres: the box is centred on it', () {
    const a = GeoPoint(59.3293, 18.0686);
    const b = GeoPoint(59.32935, 18.06866);
    final box = pastRideBounds([a, b]);
    expect(span([a, b]), greaterThanOrEqualTo(zoom16 - 1e-12));
    expect(
      (box.southwest.latitude + box.northeast.latitude) / 2,
      closeTo((a.latitude + b.latitude) / 2, 1e-9),
    );
    expect(
      (box.southwest.longitude + box.northeast.longitude) / 2,
      closeTo((a.longitude + b.longitude) / 2, 1e-9),
    );
  });

  test('a longer ride keeps its own box', () {
    const a = GeoPoint(59.3293, 18.0686);
    const b = GeoPoint(59.6519, 17.9186);
    final box = pastRideBounds([a, b]);
    expect(
      box.southwest.latitude,
      a.latitude < b.latitude ? a.latitude : b.latitude,
    );
    expect(
      box.northeast.latitude,
      a.latitude > b.latitude ? a.latitude : b.latitude,
    );
    expect(box.southwest.longitude, 17.9186);
    expect(box.northeast.longitude, 18.0686);
  });
}
