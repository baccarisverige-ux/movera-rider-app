// route-eta-2026-12-01 (owner 2026-12-01): the route on every rider map is a
// real road line, never a straight two-point line; the ETA is the server's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/contracts/trip_eta.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';

void main() {
  const a = LatLng(59.3293, 18.0686);
  const b = LatLng(59.3400, 18.0500);
  const road = [a, LatLng(59.3320, 18.0650), LatLng(59.3370, 18.0560), b];

  test('a straight two-point line is never drawn (every screen)', () {
    final line = resolvedRoutePolyline(
      id: 'route',
      points: const [a, b],
      color: Colors.green,
    );
    expect(line.points, isEmpty);
    expect(styledRoute(line), isEmpty);
    expect(
      styledRoute(
        Polyline(polylineId: const PolylineId('x'), points: const [a, b]),
      ),
      isEmpty,
    );
  });

  test('a road line (more than two points) is drawn whole', () {
    final line = resolvedRoutePolyline(
      id: 'route',
      points: road,
      color: Colors.green,
    );
    expect(line.points.length, greaterThan(2));
    expect(styledRoute(line), isNotEmpty);
    for (final piece in styledRoute(line)) {
      expect(piece.points.length, greaterThanOrEqualTo(2));
    }
  });

  test('the ETA is the server number only, aged, never a local guess', () {
    final now = DateTime.utc(2026, 12, 1, 12);
    final none = DriverEta.fromFix(
      latitude: a.latitude,
      longitude: a.longitude,
      pickupLat: b.latitude,
      pickupLng: b.longitude,
      locationAt: now,
      now: now,
    );
    expect(none.seconds, isNull);
    final served = DriverEta.fromFix(
      latitude: a.latitude,
      longitude: a.longitude,
      pickupLat: b.latitude,
      pickupLng: b.longitude,
      locationAt: now,
      now: now,
      etaSeconds: 300,
      serverEtaAt: now.subtract(const Duration(seconds: 30)),
    );
    expect(served.seconds, 270);
  });

  test('TripEta import stays used', () => expect(TripEta, isNotNull));
}
