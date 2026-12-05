// Rider job 3 (trip zoom): where a fit lands on screen. The bounds and
// padding go through the map provider's own pose maths (tiltedFitCamera,
// flat), then each ground point is projected to logical pixels.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

/// Room a pin needs around its ground point (logical px). The time bubble
/// (RouteTimeMarker, anchor 0.94): destination "Arrive by 23:48" about
/// 130 wide, pin + bubble about 80 tall above the point; pickup "8 min"
/// about 57 x 79. Taken as the larger: 65 each side, 80 above, 6 below.
const double pinHalfWidth = 65;
const double pinAbove = 80;
const double pinBelow = 6;

double _mx(double lng) => (lng + 180) / 360;
double _my(double lat) {
  final s = math.sin(lat * math.pi / 180).clamp(-0.9999, 0.9999);
  return 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi);
}

/// Screen points of the pins of the latest [landingProblems] call.
List<Offset> landed = const [];

/// What is wrong with the landing (empty: every pin with its bubble and
/// every road point lies inside [free]). [map] is the map widget's size.
List<String> landingProblems({
  required ({GeoPoint southwest, GeoPoint northeast, double padding}) fit,
  required Size map,
  required Rect free,
  required List<GeoPoint> pins,
  List<GeoPoint> road = const [],
}) {
  final pose = tiltedFitCamera(
    southwest: LatLng(fit.southwest.latitude, fit.southwest.longitude),
    northeast: LatLng(fit.northeast.latitude, fit.northeast.longitude),
    width: map.width,
    height: map.height,
    padding: fit.padding,
    maxZoom: routeFitMaxZoom,
    tilted: false,
  );
  if (pose == null) return ['no camera pose (free $free)'];
  final scale = 256 * math.pow(2, pose.zoom);
  final cx = _mx(pose.target.longitude);
  final cy = _my(pose.target.latitude);
  double dxOf(GeoPoint p) {
    var d = _mx(p.longitude) - cx;
    // The short way round the 180° meridian.
    if (d > 0.5) d -= 1;
    if (d < -0.5) d += 1;
    return d;
  }

  Offset px(GeoPoint p) => Offset(
    map.width / 2 + dxOf(p) * scale,
    map.height / 2 + (_my(p.latitude) - cy) * scale,
  );
  final bad = <String>[];
  landed = [for (final p in pins) px(p)];
  for (final pin in pins) {
    final o = px(pin);
    final room = Rect.fromLTRB(
      o.dx - pinHalfWidth,
      o.dy - pinAbove,
      o.dx + pinHalfWidth,
      o.dy + pinBelow,
    );
    if (room.left < free.left - 0.5 ||
        room.top < free.top - 0.5 ||
        room.right > free.right + 0.5 ||
        room.bottom > free.bottom + 0.5) {
      bad.add('pin+bubble $room');
    }
  }
  for (final p in road) {
    final o = px(p);
    if (!free.inflate(0.5).contains(o)) bad.add('road $o');
  }
  if (bad.isNotEmpty) {
    bad.insert(0, 'free $free, zoom ${pose.zoom.toStringAsFixed(2)}');
  }
  return bad;
}

/// Job 7 idea 2: the Choose your ride top bar ("<-", address field, "+")
/// in the owner's mockup at 402x874 (Rules/plan/
/// screens-2026-12-04-choose-ride-mockups/2-topbar-after-1-bar-with-plus.png,
/// 145 px at 3x ~ 48 pt drawn; the bar keeps its 50 pt minimum), with and
/// without stops.
const double mockupTopBarHeight = 50;
