// Rider job 3 (trip zoom), owner 2026-12-04: every zoom lands in the right
// place (pin sizes: test/fixtures/map_landing.dart): the route and both pins (with the time bubble) fully inside the
// free map above the sheet at every stop, under the top bar, never under
// the sheet. Pure maths: selectRideCameraFit -> the camera pose the map
// provider computes from it (tiltedFitCamera, flat) -> screen pixels.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';

import '../fixtures/map_landing.dart';

/// Status bar / home indicator insets used for both phones.
const double insetTop = 62;
const double insetBottom = 34;

/// Address bar under the status bar (select_ride.dart _searchBarObstruction);
/// it slides away at the full stop.
const double searchBar = 76;

/// Sheet stops, mirrored from select_ride_sheet_control.dart (no promotion):
/// low = 22 + 42 + 1 + 78 + 12 + (134 + 34) = 323; mid = low + 2*78 + 4;
/// full = selectRideMaxSheetHeight.
Map<String, double> stops(Size screen) {
  const low = 323.0;
  final full = math.max(selectRideMaxSheetHeight(mediaFor(screen)), low + 120);
  final mid = math.min(low + 2 * 78 + 4, full - 60);
  return {'low': low, 'middle': mid, 'full': full};
}

MediaQueryData mediaFor(Size screen) => MediaQueryData(
  size: screen,
  padding: const EdgeInsets.only(top: insetTop, bottom: insetBottom),
);

class _Route {
  const _Route(
    this.name,
    this.pickup,
    this.destination, [
    this.road = const [],
  ]);
  final String name;
  final GeoPoint pickup;
  final GeoPoint destination;
  final List<GeoPoint> road;
}

final routes = <_Route>[
  const _Route(
    'short north-south',
    GeoPoint(59.3326, 18.0649),
    GeoPoint(59.3429, 18.0649),
  ),
  const _Route(
    'long east-west',
    GeoPoint(59.3300, 17.8000),
    GeoPoint(59.3300, 18.3000),
  ),
  const _Route(
    'diagonal',
    GeoPoint(59.3100, 18.0200),
    GeoPoint(59.3700, 18.1100),
  ),
  const _Route(
    'road bulges outside the pin box',
    GeoPoint(59.3326, 18.0649),
    GeoPoint(59.3529, 18.0649),
    [
      GeoPoint(59.3326, 18.0649),
      GeoPoint(59.3380, 18.0900),
      GeoPoint(59.3450, 18.0950),
      GeoPoint(59.3600, 18.0700),
      GeoPoint(59.3529, 18.0649),
    ],
  ),
  const _Route(
    'pickup == destination',
    GeoPoint(59.3326, 18.0649),
    GeoPoint(59.3326, 18.0649),
  ),
];

void main() {
  for (final screen in const [Size(390, 844), Size(402, 874)]) {
    final s = stops(screen);
    final mapHeight = screen.height - s['low']!;
    for (final stop in s.entries) {
      final slide = stop.key == 'full' ? 1.0 : 0.0;
      final topBar = insetTop + searchBar * (1 - slide);
      final free = Rect.fromLTRB(
        0,
        topBar,
        screen.width,
        screen.height - stop.value,
      );
      for (final r in routes) {
        test('${screen.width.toInt()}x${screen.height.toInt()} ${stop.key} '
            '${r.name}: route and pins land in the free map', () {
          final fit = selectRideCameraFit(
            pickup: r.pickup,
            destination: r.destination,
            mapHeight: mapHeight,
            bottomObstruction: stop.value - s['low']!,
            topObstruction: insetTop + searchBar,
            route: r.road,
          );
          final bad = landingProblems(
            fit: fit,
            map: Size(screen.width, mapHeight),
            free: free,
            pins: [r.pickup, r.destination],
            road: r.road,
          );
          expect(bad, isEmpty, reason: '$bad');
        });
      }
    }
  }
}
