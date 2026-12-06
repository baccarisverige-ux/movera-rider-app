// Plan your ride step 5b (Fable 2026-12-06): the approximate road km of a
// Recent or search row, from what Choose your ride already priced. No new
// network call; constants fixed (no admin setting).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/domain/approx_road_km.dart';

const _here = GeoPoint(59.3326, 18.0649);

/// [m] metres due north of [p] (haversine, R 6371 km).
GeoPoint _north(GeoPoint p, double m) =>
    GeoPoint(p.latitude + m / 6371000 * 180 / math.pi, p.longitude);

PlaceRoad _saved({
  int road = 3000,
  int straight = 2000,
  GeoPoint from = _here,
}) => PlaceRoad(roadMeters: road, straightMeters: straight, from: from);

void main() {
  final place = _north(_here, 2000); // 2.0 km straight

  test('constants are fixed', () {
    expect(ApproxRoadKm.nearFromMeters, 500);
    expect(ApproxRoadKm.minStraightMeters, 300);
    expect(ApproxRoadKm.minRatio, 1.0);
    expect(ApproxRoadKm.maxRatio, 3.0);
  });

  test('nothing saved: straight km', () {
    expect(approxRoadKm(here: _here, place: place), closeTo(2.0, 1e-6));
  });

  test('missing points: null', () {
    expect(approxRoadKm(here: null, place: place, saved: _saved()), isNull);
    expect(approxRoadKm(here: _here, place: null, saved: _saved()), isNull);
  });

  test('here within 500 m of the saved start: the exact saved road km', () {
    final saved = _saved(road: 4200, from: _north(_here, 499));
    expect(approxRoadKm(here: _here, place: place, saved: saved), 4.2);
  });

  test('501 m away: straight x ratio (3000/2000 = 1.5)', () {
    final saved = _saved(road: 3000, straight: 2000, from: _north(_here, 501));
    expect(
      approxRoadKm(here: _here, place: place, saved: saved),
      closeTo(3.0, 1e-6),
    );
  });

  test('ratio 0.9 or 3.1 is not used: straight km', () {
    for (final road in [1800, 6200]) {
      final saved = _saved(
        road: road,
        straight: 2000,
        from: _north(_here, 5000),
      );
      expect(
        approxRoadKm(here: _here, place: place, saved: saved),
        closeTo(2.0, 1e-6),
        reason: 'road $road',
      );
    }
  });

  test('ratio 1.0 and 3.0 are used', () {
    for (final (road, km) in [(2000, 2.0), (6000, 6.0)]) {
      final saved = _saved(
        road: road,
        straight: 2000,
        from: _north(_here, 5000),
      );
      expect(
        approxRoadKm(here: _here, place: place, saved: saved),
        closeTo(km, 1e-6),
      );
    }
  });

  test('saved straight 299 m: no ratio, straight km', () {
    final saved = _saved(road: 500, straight: 299, from: _north(_here, 5000));
    expect(
      approxRoadKm(here: _here, place: place, saved: saved),
      closeTo(2.0, 1e-6),
    );
  });

  test('saved straight 300 m: ratio used', () {
    final saved = _saved(road: 450, straight: 300, from: _north(_here, 5000));
    expect(
      approxRoadKm(here: _here, place: place, saved: saved),
      closeTo(3.0, 1e-6),
    );
  });
}
