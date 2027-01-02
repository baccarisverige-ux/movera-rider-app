// Rider job 3 (trip zoom), owner 2026-12-04: every zoom lands in the right
// place (pin sizes: test/fixtures/map_landing.dart): the route and both
// pins (with the time bubble) fully inside the free map above the sheet at
// the low and middle stops, under the top bar, never under the sheet. The
// full stop keeps the middle stop's camera (Fable step 2a). Pure maths: selectRideCameraFit -> the camera pose the map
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

/// Address bar under the status bar (select_ride.dart _searchBarObstruction),
/// from the measured bar: the mockup's height (job 7 idea 2) gives 76.
final double searchBar = selectRideTopObstruction(mockupTopBarHeight);

/// Job 7 idea 2: the bar with a "via" line and the stops notice under the
/// destination (two extra 12 pt lines in the grey field).
const double tallTopBarHeight = mockupTopBarHeight + 36;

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

({GeoPoint southwest, GeoPoint northeast, double padding}) _fitAt(
  _Route r,
  Size screen,
  Map<String, double> s,
  double sheet, {
  double? top,
}) => selectRideCameraFit(
  pickup: r.pickup,
  destination: r.destination,
  mapWidth: screen.width,
  mapHeight: screen.height - s['low']!,
  bottomObstruction:
      selectRideFramingSheet(sheet: sheet, middle: s['middle']!) - s['low']!,
  topObstruction: top ?? insetTop + searchBar,
  route: r.road,
);

void main() {
  // New rider design (owner 2027-01-02): the top box stands 11 under the safe area.
  test('the top box gives an obstruction of 79', () {
    expect(searchBar, 79);
  });

  for (final screen in const [Size(390, 844), Size(402, 874)]) {
    final s = stops(screen);
    final mapHeight = screen.height - s['low']!;
    final name = '${screen.width.toInt()}x${screen.height.toInt()}';
    for (final stop in ['low', 'middle']) {
      final free = Rect.fromLTRB(
        0,
        insetTop + searchBar,
        screen.width,
        screen.height - s[stop]!,
      );
      for (final r in routes) {
        test('$name $stop ${r.name}: route and pins land in the free map', () {
          final bad = landingProblems(
            fit: _fitAt(r, screen, s, s[stop]!),
            map: Size(screen.width, mapHeight),
            free: free,
            pins: [r.pickup, r.destination],
            road: r.road,
          );
          expect(bad, isEmpty, reason: '$bad');
        });
      }
    }
    // Fable: the full stop has no framing of its own (middle's).
    for (final r in routes) {
      test('$name full ${r.name}: same camera as the middle stop', () {
        final full = _fitAt(r, screen, s, s['full']!);
        final middle = _fitAt(r, screen, s, s['middle']!);
        String key(GeoPoint p) => '${p.latitude},${p.longitude}';
        expect(key(full.southwest), key(middle.southwest));
        expect(key(full.northeast), key(middle.northeast));
        expect(full.padding, middle.padding);
      });
    }

    final middleFree = Rect.fromLTRB(
      0,
      insetTop + searchBar,
      screen.width,
      screen.height - s['middle']!,
    );
    test('$name middle: a very long route (city -> Arlanda, 36 km) stays '
        'readable', () {
      const r = _Route(
        'city -> Arlanda',
        GeoPoint(59.3326, 18.0649),
        GeoPoint(59.6519, 17.9186),
      );
      final bad = landingProblems(
        fit: _fitAt(r, screen, s, s['middle']!),
        map: Size(screen.width, mapHeight),
        free: middleFree,
        pins: [r.pickup, r.destination],
      );
      expect(bad, isEmpty, reason: '$bad');
      // R-007: never a dot. The route fills the free height left by the
      // pin room (within a pixel).
      final tall = (landed[0].dy - landed[1].dy).abs();
      expect(tall, greaterThan(middleFree.height - 80 - 6 - 1));
      expect(tall, greaterThan(100));
    });

    test('$name middle: a route across the 180° meridian lands short way '
        'round', () {
      const r = _Route(
        'across 180°',
        GeoPoint(-17.30, 179.80),
        GeoPoint(-17.20, -179.85),
      );
      final fit = _fitAt(r, screen, s, s['middle']!);
      expect(
        fit.southwest.longitude,
        greaterThan(fit.northeast.longitude),
        reason: 'bounds cross the meridian (west edge east of the east edge)',
      );
      final bad = landingProblems(
        fit: fit,
        map: Size(screen.width, mapHeight),
        free: middleFree,
        pins: [r.pickup, r.destination],
      );
      expect(bad, isEmpty, reason: '$bad');
      expect((landed[0].dx - landed[1].dx).abs(), greaterThan(100));
    });

    // Job 7 idea 2: a via line and the stops notice make the bar taller;
    // the camera's top follows it.
    final tallTop = insetTop + selectRideTopObstruction(tallTopBarHeight);
    for (final stop in ['low', 'middle']) {
      for (final r in routes) {
        test('$name $stop ${r.name}: under a bar with via line and notice', () {
          final bad = landingProblems(
            fit: _fitAt(r, screen, s, s[stop]!, top: tallTop),
            map: Size(screen.width, mapHeight),
            free: Rect.fromLTRB(
              0,
              tallTop,
              screen.width,
              screen.height - s[stop]!,
            ),
            pins: [r.pickup, r.destination],
            road: r.road,
          );
          expect(bad, isEmpty, reason: '$bad');
        });
      }
    }
  }
}
