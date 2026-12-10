// Owner 2026-12-10 (map cars): cars move like real cars.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

void main() {
  // An L-shaped street: 100 m north, then a right turn, 100 m east.
  final rightTurn = CarPath(const [
    MeterPoint(0, 0),
    MeterPoint(0, 100),
    MeterPoint(100, 100),
  ]);

  test('shortestTurn takes the short way round', () {
    expect(shortestTurn(350, 10), 20);
    expect(shortestTurn(10, 350), -20);
    expect(shortestTurn(90, 270).abs(), 180);
  });

  test('a corner is an arc: the heading never jumps', () {
    var last = rightTurn.at(0).heading;
    for (var s = 0.5; s <= rightTurn.length; s += 0.5) {
      final h = rightTurn.at(s).heading;
      expect(
        shortestTurn(last, h).abs(),
        lessThan(10),
        reason: 'heading step at $s m',
      );
      last = h;
    }
    expect(rightTurn.at(0).heading, closeTo(0, 1)); // north
    expect(rightTurn.at(rightTurn.length).heading, closeTo(90, 1)); // east
  });

  test('the arc cuts the corner by about the corner radius', () {
    // The path's closest approach to the street corner (0, 100).
    final s = rightTurn.project(const MeterPoint(0, 100));
    final p = rightTurn.at(s).point;
    final d = (p - const MeterPoint(0, 100)).length;
    // A 90° fillet of radius 8 passes 8·(√2 − 1) ≈ 3.3 m inside the corner.
    expect(d, closeTo(8 * (math.sqrt2 - 1), 0.5));
  });

  test('slower in the turn, steady on the straights', () {
    final straight = rightTurn.speeds[rightTurn.points.length ~/ 6];
    final mid = rightTurn.project(const MeterPoint(0, 100));
    final i = rightTurn.distances.indexWhere((d) => d >= mid);
    expect(rightTurn.speeds[i], lessThan(straight * 0.7));
    expect(straight, closeTo(9, 0.01));
  });

  test('a U-turn is a half circle, never a spin on the spot', () {
    final u = CarPath(const [
      MeterPoint(0, 0),
      MeterPoint(0, 60),
      MeterPoint(0, 0),
    ]);
    var last = u.at(0).heading;
    var turned = 0.0;
    for (var s = 0.5; s <= u.length; s += 0.5) {
      final h = u.at(s).heading;
      final step = shortestTurn(last, h);
      expect(step.abs(), lessThan(12), reason: 'at $s m');
      turned += step;
      last = h;
    }
    // About 180°: the half circle ends a lane to the side, then the car
    // angles back onto the street line (no spin: every step is small).
    expect(turned.abs(), closeTo(180, 20));
  });

  test('a driver fix is projected on the route, and the car drives along '
      'it (not across)', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 0, now: 0);
    // A fix 3 m off the road, after the corner.
    final s = rightTurn.project(const MeterPoint(60, 103));
    car.driveAlong(rightTurn, s, 10, 0);
    for (var t = 0.0; t <= 10; t += 0.25) {
      final p = car.pose(t).position;
      // Always on the road: near x = 0 or near y = 100 (or on the arc).
      final off = math.min(p.x.abs(), (p.y - 100).abs());
      expect(off, lessThan(3.5), reason: 'at $t s: $p');
    }
    expect(car.pose(10).position.x, closeTo(60, 0.5));
  });

  test('the drawn heading follows the motion and a stopped car keeps it', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 0, now: 0);
    car.driveAlong(rightTurn, rightTurn.length, 30, 0);
    double h = 0;
    for (var t = 0.0; t <= 31; t += 1 / 60) {
      h = car.pose(t).heading;
    }
    expect(h, closeTo(90, 1));
    for (var t = 31.0; t <= 40; t += 1 / 60) {
      h = car.pose(t).heading;
    }
    expect(h, closeTo(90, 1), reason: 'stopped: keeps its heading');
  });

  test('cars fade in and out in 0.3 s', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 90, now: 0);
    expect(car.pose(0).alpha, 0);
    expect(car.pose(0.15).alpha, closeTo(0.5, 0.01));
    expect(car.pose(0.3).alpha, 1);
    car.leave(1);
    expect(car.pose(1.15).alpha, closeTo(0.5, 0.01));
    expect(car.gone(1.31), isTrue);
  });

  test('a free car: a short move along its heading glides; a move across '
      'blocks fades to the new place', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 0, now: 0);
    car.pose(1);
    car.moveTo(const MeterPoint(0, 30), 1, seconds: 5);
    expect(car.pose(3.5).position.y, inExclusiveRange(1, 29));
    // Sideways 80 m: no slide through the block; it fades there.
    car.pose(7);
    car.moveTo(const MeterPoint(80, 30), 7);
    expect(car.pose(7.1).position.x, 0, reason: 'holds while it fades out');
    expect(car.pose(7.1).alpha, lessThan(1));
    final after = car.pose(7.31);
    expect(after.position.x, 80);
    expect(car.pose(7.7).alpha, 1);
  });

  test('a gap over 500 m fades instead of sliding', () {
    final car = CarTrack(const MeterPoint(0, 0), heading: 0, now: 0);
    car.pose(1);
    final far = CarPath(const [MeterPoint(0, 900), MeterPoint(0, 1000)]);
    car.driveAlong(far, 100, 5, 1);
    expect(car.pose(1.1).position.y, 0);
    expect(car.pose(1.31).position.y, closeTo(1000, 0.01));
  });

  test('metres <-> lat/lng round trip', () {
    const frame = MeterFrame(GeoPoint(59.33, 18.06));
    final m = frame.toMeters(const GeoPoint(59.331, 18.062));
    final back = frame.toGeo(m);
    expect(back.latitude, closeTo(59.331, 1e-9));
    expect(back.longitude, closeTo(18.062, 1e-9));
    expect(m.y, closeTo(111.2, 0.5));
  });
}
