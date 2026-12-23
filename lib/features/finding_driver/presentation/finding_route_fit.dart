import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Size;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/point_under_pin.dart';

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

/// The search map never stands closer than this (owner 2026-12-23, picture
/// search-top/search-zoom.png, A). Other screens keep [routeFitMaxZoom].
const double searchMaxZoom = 14.5;

/// Where the camera stands for [findingRouteFit] on a map of [size]. A route
/// that would come closer than [searchMaxZoom] stops there, with its middle
/// in the middle of the free band; a longer route is as it was.
CameraPosition? findingRoutePose({
  required List<LatLng> points,
  required Size size,
  required double topObstruction,
  required double bottomObstruction,
}) {
  final fit = findingRouteFit(
    points: points,
    viewportHeight: size.height,
    topObstruction: topObstruction,
    bottomObstruction: bottomObstruction,
  );
  final pose = tiltedFitCamera(
    southwest: fit.bounds.southwest,
    northeast: fit.bounds.northeast,
    width: size.width,
    height: size.height,
    padding: fit.padding,
    maxZoom: routeFitMaxZoom,
    tilted: false,
  );
  if (pose == null || pose.zoom <= searchMaxZoom) return pose;
  final lat = points.map((p) => p.latitude);
  final lng = points.map((p) => p.longitude);
  return searchPoseAt(
    LatLng(
      (lat.reduce(math.min) + lat.reduce(math.max)) / 2,
      (lng.reduce(math.min) + lng.reduce(math.max)) / 2,
    ),
    topObstruction: topObstruction,
    bottomObstruction: bottomObstruction,
  );
}

/// [point] at [searchMaxZoom], in the middle between the top buttons and the
/// sheet.
CameraPosition searchPoseAt(
  LatLng point, {
  required double topObstruction,
  required double bottomObstruction,
}) => CameraPosition(
  target: setPickupCameraFor(
    point,
    searchMaxZoom,
    (bottomObstruction - topObstruction) / 2,
  ),
  zoom: searchMaxZoom,
);

/// The lowest zoom while the pickup is changed (owner 2026-12-23): the free
/// circle of [radius] metres keeps at least 40 % of the map's [width].
double pickupEditMinZoom({
  required double radius,
  required double width,
  required double latitude,
}) {
  if (radius <= 0 || width <= 0) return 14;
  final metresPerPoint = 2 * radius / (0.4 * width);
  final ground = 156543.03392 * math.cos(latitude * math.pi / 180);
  return (math.log(ground / metresPerPoint) / math.ln2).clamp(13.0, 15.5);
}
