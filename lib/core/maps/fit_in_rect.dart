import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/maps/camera_tilt.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

/// Rider job 3 (trip zoom, Fable step 2a): exact landing.
///
/// The bounds the WHOLE [viewport] shows when [points] are framed in the
/// part of it that is not [covered] (top bar, sheet), keeping [markerRoom]
/// around them for the pins and their time bubbles. Passed to fitBounds
/// with padding 0, the map lands with every point inside
/// `viewport - covered - markerRoom` (the plugin's own bounds fit lands
/// on the same pose: the bounds have the viewport's exact aspect).
///
/// Mercator world units as [tiltedFitCamera]. Scale = min(inner width /
/// points' world width, inner height / world height), capped at
/// [maxZoom]; the points' centre sits at the inner rect's centre. When the
/// inner rect would be under [minInner] px either way, [markerRoom] shrinks
/// proportionally, never [covered] (R-007: a long route never a dot).
/// A route across the 180° meridian is framed the short way round: the
/// returned southwest longitude is then greater than the northeast one.
({GeoPoint southwest, GeoPoint northeast}) viewportBoundsFor({
  required List<GeoPoint> points,
  required Size viewport,
  required EdgeInsets covered,
  required EdgeInsets markerRoom,
  double maxZoom = routeFitMaxZoom,
  double minInner = 40,
}) {
  assert(points.isNotEmpty);
  // World x, unwrapped across the widest empty gap (antimeridian).
  final xs = [for (final p in points) _worldX(p.longitude)]..sort();
  var gap = xs.first + 1 - xs.last;
  var start = xs.first;
  for (var i = 1; i < xs.length; i++) {
    if (xs[i] - xs[i - 1] > gap) {
      gap = xs[i] - xs[i - 1];
      start = xs[i];
    }
  }
  final unwrapped = [for (final x in xs) x < start ? x + 1 : x];
  final minX = unwrapped.reduce(math.min);
  final maxX = unwrapped.reduce(math.max);
  final ys = [for (final p in points) _worldY(p.latitude)];
  final minY = ys.reduce(math.min);
  final maxY = ys.reduce(math.max);

  final room = _shrunk(viewport, covered, markerRoom, minInner);
  final inner = Rect.fromLTRB(
    covered.left + room.left,
    covered.top + room.top,
    viewport.width - covered.right - room.right,
    viewport.height - covered.bottom - room.bottom,
  );
  final innerW = math.max(inner.width, 1.0);
  final innerH = math.max(inner.height, 1.0);
  final maxScale = 256 * math.pow(2, maxZoom).toDouble();
  final dx = maxX - minX;
  final dy = maxY - minY;
  var scale = maxScale;
  if (dx > 1e-12) scale = math.min(scale, innerW / dx);
  if (dy > 1e-12) scale = math.min(scale, innerH / dy);

  final cx = (minX + maxX) / 2;
  final cy = (minY + maxY) / 2;
  final left = cx - inner.center.dx / scale;
  final right = left + viewport.width / scale;
  final top = cy - inner.center.dy / scale;
  final bottom = top + viewport.height / scale;
  return (
    southwest: GeoPoint(_latitude(bottom), _longitude(left)),
    northeast: GeoPoint(_latitude(top), _longitude(right)),
  );
}

EdgeInsets _shrunk(Size v, EdgeInsets covered, EdgeInsets room, double min) {
  double factor(double free, double marker) {
    if (free - marker >= min || marker <= 0) return 1;
    return ((free - min) / marker).clamp(0.0, 1.0);
  }

  final fx = factor(v.width - covered.horizontal, room.horizontal);
  final fy = factor(v.height - covered.vertical, room.vertical);
  return EdgeInsets.fromLTRB(
    room.left * fx,
    room.top * fy,
    room.right * fx,
    room.bottom * fy,
  );
}

double _worldX(double longitude) {
  final x = (longitude + 180) / 360;
  return x - x.floorToDouble();
}

double _worldY(double latitude) {
  final lat = latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180;
  return (1 - math.log(math.tan(lat) + 1 / math.cos(lat)) / math.pi) / 2;
}

double _latitude(double y) {
  final n = math.pi * (1 - 2 * y.clamp(0.0, 1.0));
  return math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
}

double _longitude(double x) {
  final l = x * 360 - 180;
  return (l + 180) % 360 - 180;
}
