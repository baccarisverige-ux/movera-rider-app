import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_route_fit.dart';

/// Owner 2026-11-30 ("Keep map zoom like that by default"): the searching
/// map frames the whole route, pickup to destination, in the free band
/// between the top buttons and the sheet (or the popup).
void main() {
  const pickup = LatLng(59.1955, 17.6253); // Södertälje
  const dest = LatLng(59.3326, 18.0649); // Stockholm

  test('the whole route is inside the bounds', () {
    final fit = findingRouteFit(
      points: const [pickup, LatLng(59.25, 17.8), dest],
      viewportHeight: 552,
      topObstruction: 123,
      bottomObstruction: 66,
    );
    expect(fit.bounds.contains(pickup), isTrue);
    expect(fit.bounds.contains(dest), isTrue);
  });

  test('room is kept for the top bar and the sheet', () {
    final fit = findingRouteFit(
      points: const [pickup, dest],
      viewportHeight: 852,
      topObstruction: 123,
      bottomObstruction: 258,
    );
    final span = dest.latitude - pickup.latitude;
    final north = fit.bounds.northeast.latitude - dest.latitude;
    final south = pickup.latitude - fit.bounds.southwest.latitude;
    expect(north, greaterThan(0));
    expect(south, greaterThan(north)); // the sheet/popup is taller
    final usable = 852 - 80 - 123 - 258;
    expect(north, closeTo(span * 123 / usable, 1e-9));
    expect(south, closeTo(span * 258 / usable, 1e-9));
  });

  test('pickup and destination close together never zoom to buildings', () {
    final fit = findingRouteFit(
      points: const [pickup, pickup],
      viewportHeight: 552,
      topObstruction: 0,
      bottomObstruction: 0,
    );
    expect(
      fit.bounds.northeast.latitude - fit.bounds.southwest.latitude,
      greaterThanOrEqualTo(0.002 - 1e-9),
    );
  });

  // Owner 2026-12-23 (picture search-zoom.png, A): the search map never
  // stands closer than 14.5; a longer route is as it was.
  group('the search has its own closest zoom', () {
    const size = Size(390, 844);
    const near = LatLng(59.1977, 17.6275); // about 300 m
    CameraPosition pose(LatLng to, double top, double bottom) =>
        findingRoutePose(
          points: [pickup, to],
          size: size,
          topObstruction: top,
          bottomObstruction: bottom,
        )!;

    CameraPosition before(LatLng to, double top, double bottom) {
      final fit = findingRouteFit(
        points: [pickup, to],
        viewportHeight: size.height,
        topObstruction: top,
        bottomObstruction: bottom,
      );
      return tiltedFitCamera(
        southwest: fit.bounds.southwest,
        northeast: fit.bounds.northeast,
        width: size.width,
        height: size.height,
        padding: fit.padding,
        maxZoom: routeFitMaxZoom,
        tilted: false,
      )!;
    }

    /// How far down the screen [at] stands.
    double y(CameraPosition c, LatLng at) {
      final metres =
          156543.03392 *
          math.cos(at.latitude * math.pi / 180) /
          math.pow(2, c.zoom);
      return size.height / 2 +
          (c.target.latitude - at.latitude) * 111320 / metres;
    }

    for (final (name, top, bottom) in [
      ('sheet low', 111.0, 258.0),
      ('sheet high', 111.0, 600.0),
    ]) {
      test('a route of 300 m, $name: 14.5, all of it in the free part', () {
        expect(before(near, 111, 258).zoom, greaterThan(16));
        final now = pose(near, top, bottom);
        expect(now.zoom, 14.5);
        for (final at in const [pickup, near]) {
          expect(y(now, at), greaterThan(top));
          expect(y(now, at), lessThan(size.height - bottom));
        }
      });
    }

    test('a route of 20 km and more is as it was', () {
      final was = before(dest, 111, 258);
      final now = pose(dest, 111, 258);
      expect(was.zoom, lessThan(14.5));
      expect(now, was);
    });
  });

  // Owner 2026-12-23: while the pickup is changed the free circle stays
  // about 40 % of the screen's width at the least.
  group('the lowest zoom of Adjust location', () {
    double zoom(double radius, {double width = 390}) =>
        pickupEditMinZoom(radius: radius, width: width, latitude: 59.2);
    test('300 m: its diameter is 40 % of the width', () {
      final z = zoom(300);
      final metres =
          156543.03392 * math.cos(59.2 * math.pi / 180) / math.pow(2, z);
      expect(600 / metres, closeTo(0.4 * 390, 0.5));
    });
    test('never under 13 or over 15.5; without a circle 14', () {
      expect(zoom(5000), 13);
      expect(zoom(30), 15.5);
      expect(zoom(0), 14);
    });
  });
}
