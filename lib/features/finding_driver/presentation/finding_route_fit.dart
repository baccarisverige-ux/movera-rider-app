import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Owner 2026-11-30 ("Keep map zoom like that by default"): the searching
/// map frames the whole route (pickup, stops, destination) in the part of
/// the map that is not covered by the top buttons ([topObstruction]) or the
/// bottom sheet ([bottomObstruction]).
///
/// google_maps_flutter only takes one uniform padding for
/// `newLatLngBounds`, so the covered parts are reserved by stretching the
/// bounds north and south: the real points land in the free band.
({LatLngBounds bounds, double padding}) findingRouteFit({
  required List<LatLng> points,
  required double viewportHeight,
  required double topObstruction,
  required double bottomObstruction,
  double edgePadding = 40,
}) {
  assert(points.isNotEmpty);
  const minSpan = 0.002; // about 200 m: never zoom to building level.
  var south = points.first.latitude;
  var north = south;
  var west = points.first.longitude;
  var east = west;
  for (final p in points) {
    south = math.min(south, p.latitude);
    north = math.max(north, p.latitude);
    west = math.min(west, p.longitude);
    east = math.max(east, p.longitude);
  }
  if (north - south < minSpan) {
    final mid = (north + south) / 2;
    south = mid - minSpan / 2;
    north = mid + minSpan / 2;
  }
  if (east - west < minSpan) {
    final mid = (east + west) / 2;
    west = mid - minSpan / 2;
    east = mid + minSpan / 2;
  }
  final full = math.max(viewportHeight - 2 * edgePadding, 1.0);
  final top = math.max(topObstruction, 0.0);
  final bottom = math.max(bottomObstruction, 0.0);
  final usable = math.max(full - top - bottom, full * 0.25);
  final degPerPx = (north - south) / usable;
  return (
    bounds: LatLngBounds(
      southwest: LatLng(math.max(south - bottom * degPerPx, -85.0), west),
      northeast: LatLng(math.min(north + top * degPerPx, 85.0), east),
    ),
    padding: edgePadding,
  );
}
