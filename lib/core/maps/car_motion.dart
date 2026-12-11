import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

/// Owner 2026-12-10 (map cars): how a car moves on the map so it looks real.
///
/// * It follows a road polyline; corners are rounded with a small arc
///   ([CarPath.cornerRadius], about 8 m) and a U-turn is a half circle, so
///   the car never snaps 90° or spins on the spot.
/// * It slows into turns and speeds up out of them (the lateral grip limits
///   the speed on a curve), at a constant speed on straights.
/// * Its heading is the road's direction at each moment; the drawn heading
///   turns along the shortest angle and never faces sideways to its motion.
/// * A car that stops keeps its last heading; cars fade in and out (0.3 s);
///   a gap of more than [CarTrack.snapMeters] fades to the new place.
///
/// Positions are worked out in metres around a reference point (an
/// equirectangular projection, exact enough for a city map).

/// A point in metres east ([x]) and north ([y]) of a reference.
@immutable
class MeterPoint {
  const MeterPoint(this.x, this.y);

  final double x;
  final double y;

  MeterPoint operator +(MeterPoint o) => MeterPoint(x + o.x, y + o.y);
  MeterPoint operator -(MeterPoint o) => MeterPoint(x - o.x, y - o.y);
  MeterPoint operator *(double k) => MeterPoint(x * k, y * k);
  double get length => math.sqrt(x * x + y * y);
  double dot(MeterPoint o) => x * o.x + y * o.y;
  double cross(MeterPoint o) => x * o.y - y * o.x;
  MeterPoint get unit {
    final l = length;
    return l == 0 ? this : MeterPoint(x / l, y / l);
  }

  /// Degrees clockwise from north of this direction.
  double get bearing => (math.atan2(x, y) * 180 / math.pi) % 360;

  @override
  String toString() =>
      'MeterPoint(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

/// Lat/lng to metres and back, around [origin].
@immutable
class MeterFrame {
  const MeterFrame(this.origin);

  final GeoPoint origin;

  static const double _earth = 6371008.8;
  double get _k => math.cos(origin.latitude * math.pi / 180);

  MeterPoint toMeters(GeoPoint p) => MeterPoint(
    (p.longitude - origin.longitude) * math.pi / 180 * _earth * _k,
    (p.latitude - origin.latitude) * math.pi / 180 * _earth,
  );

  GeoPoint toGeo(MeterPoint m) => GeoPoint(
    origin.latitude + m.y / _earth * 180 / math.pi,
    origin.longitude + m.x / (_earth * _k) * 180 / math.pi,
  );
}

/// Shortest signed turn from [from] to [to], in degrees (-180..180].
double shortestTurn(double from, double to) {
  final d = (to - from) % 360;
  return d > 180 ? d - 360 : d;
}

/// A road path the car drives: the polyline with its corners rounded,
/// sampled densely, with the distance, heading and a safe speed at each
/// sample.
class CarPath {
  CarPath._(this.points, this.distances, this.headings, this.speeds);

  /// Builds the drive along [corners] (metres). Corners turn on an arc of
  /// [cornerRadius] (shortened where the streets are short); a turn of more
  /// than 150° is a U-turn: a half circle of [cornerRadius].
  factory CarPath(
    List<MeterPoint> corners, {
    double cornerRadius = 8,
    double cruise = 9, // m/s, about 32 km/h on city streets
    double grip = 2.2, // m/s², the lateral acceleration a car turns with
    double brake = 1.6, // m/s², how hard it slows and speeds up
  }) {
    final pts = <MeterPoint>[];
    final clean = <MeterPoint>[];
    for (final c in corners) {
      if (clean.isEmpty || (c - clean.last).length > 0.05) clean.add(c);
    }
    if (clean.length == 1) {
      return CarPath._([clean.first], [0], [0], [0]);
    }
    pts.add(clean.first);
    for (var i = 1; i < clean.length - 1; i++) {
      final a = clean[i - 1], v = clean[i], b = clean[i + 1];
      final inDir = (v - a).unit, outDir = (b - v).unit;
      final turn = math.acos(inDir.dot(outDir).clamp(-1.0, 1.0)); // radians
      if (turn < 0.03) {
        pts.add(v);
        continue;
      }
      final left = inDir.cross(outDir) > 0;
      if (turn > 150 * math.pi / 180) {
        // U-turn: a half circle from v, to the side the next leg lies on.
        final side = left
            ? MeterPoint(-inDir.y, inDir.x)
            : MeterPoint(inDir.y, -inDir.x);
        final centre = v + side * cornerRadius;
        final start = v - centre;
        for (var k = 0; k <= 18; k++) {
          final ang = (left ? 1 : -1) * math.pi * k / 18;
          pts.add(centre + _rotate(start, ang));
        }
        continue;
      }
      // Fillet: cut back d on both legs, join with an arc of radius r.
      final maxCut = math.min((v - a).length, (b - v).length) / 2;
      var r = cornerRadius;
      var cut = r * math.tan(turn / 2);
      if (cut > maxCut) {
        cut = maxCut;
        r = cut / math.tan(turn / 2);
      }
      final p0 = v - inDir * cut;
      final normal = left
          ? MeterPoint(-inDir.y, inDir.x)
          : MeterPoint(inDir.y, -inDir.x);
      final centre = p0 + normal * r;
      final start = p0 - centre;
      final steps = math.max(3, (turn * 180 / math.pi / 6).ceil());
      for (var k = 0; k <= steps; k++) {
        final ang = (left ? 1 : -1) * turn * k / steps;
        pts.add(centre + _rotate(start, ang));
      }
    }
    pts.add(clean.last);
    // Densify the straights (every 2 m) so speed and heading are smooth.
    final dense = <MeterPoint>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final n = ((b - a).length / 2).ceil();
      for (var k = 1; k <= n; k++) {
        dense.add(a + (b - a) * (k / n));
      }
    }
    final dist = <double>[0];
    for (var i = 1; i < dense.length; i++) {
      dist.add(dist.last + (dense[i] - dense[i - 1]).length);
    }
    final heads = <double>[];
    for (var i = 0; i < dense.length; i++) {
      final a = dense[math.max(0, i - 1)];
      final b = dense[math.min(dense.length - 1, i + 1)];
      heads.add(
        (b - a).length == 0
            ? (heads.isEmpty ? 0 : heads.last)
            : (b - a).bearing,
      );
    }
    // Speed: the grip limit on curves, then limited braking and speeding up
    // (a forward and a backward pass), from rest at both ends... except that
    // a car on a long drive does not stop at the ends of each piece, so the
    // ends are at cruise and only curves slow it.
    final v = List<double>.filled(dense.length, cruise);
    for (var i = 1; i < dense.length - 1; i++) {
      final ds = dist[i + 1] - dist[i - 1];
      final dh = shortestTurn(heads[i - 1], heads[i + 1]).abs() * math.pi / 180;
      if (ds > 0 && dh > 0) {
        final k = dh / ds; // curvature, 1/m
        v[i] = math.min(cruise, math.sqrt(grip / k));
      }
    }
    for (var i = 1; i < v.length; i++) {
      final ds = dist[i] - dist[i - 1];
      v[i] = math.min(v[i], math.sqrt(v[i - 1] * v[i - 1] + 2 * brake * ds));
    }
    for (var i = v.length - 2; i >= 0; i--) {
      final ds = dist[i + 1] - dist[i];
      v[i] = math.min(v[i], math.sqrt(v[i + 1] * v[i + 1] + 2 * brake * ds));
    }
    return CarPath._(dense, dist, heads, v);
  }

  static MeterPoint _rotate(MeterPoint p, double ang) => MeterPoint(
    p.x * math.cos(ang) - p.y * math.sin(ang),
    p.x * math.sin(ang) + p.y * math.cos(ang),
  );

  final List<MeterPoint> points;
  final List<double> distances;
  final List<double> headings;
  final List<double> speeds;

  double get length => distances.last;

  int _index(double s) {
    var lo = 0, hi = distances.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (distances[mid] <= s) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// The point and heading [s] metres along.
  ({MeterPoint point, double heading}) at(double s) {
    if (points.length == 1) {
      return (point: points.first, heading: headings.first);
    }
    final c = s.clamp(0.0, length);
    final i = math.min(_index(c), points.length - 2);
    final seg = distances[i + 1] - distances[i];
    final t = seg == 0 ? 0.0 : (c - distances[i]) / seg;
    final h = headings[i] + shortestTurn(headings[i], headings[i + 1]) * t;
    return (
      point: points[i] + (points[i + 1] - points[i]) * t,
      heading: h % 360,
    );
  }

  /// The distance along the path closest to [p] (a GPS fix projected on the
  /// route).
  double project(MeterPoint p) {
    var best = 0.0, bestD = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i], b = points[i + 1];
      final ab = b - a;
      final l2 = ab.dot(ab);
      final t = l2 == 0 ? 0.0 : ((p - a).dot(ab) / l2).clamp(0.0, 1.0);
      final d = (a + ab * t - p).length;
      if (d < bestD) {
        bestD = d;
        best = distances[i] + (distances[i + 1] - distances[i]) * t;
      }
    }
    return best;
  }

  /// The time the drive from [from] to [to] metres takes at the path's
  /// speeds (slower in turns).
  double secondsBetween(double from, double to) {
    var t = 0.0;
    final a = _index(from), b = _index(to);
    for (var i = a; i < b && i < points.length - 1; i++) {
      final ds = distances[i + 1] - distances[i];
      final v = math.max(0.5, (speeds[i] + speeds[i + 1]) / 2);
      t += ds / v;
    }
    return t;
  }

  /// Where the car is after [fraction] of the drive from [from] to [to]
  /// metres, in time (not distance): slower in the turns, steady on
  /// straights.
  double distanceAtTimeFraction(double from, double to, double fraction) {
    if (to <= from) return from;
    final total = secondsBetween(from, to);
    if (total <= 0) return from + (to - from) * fraction;
    final goal = total * fraction.clamp(0.0, 1.0);
    var t = 0.0;
    final a = _index(from);
    for (var i = a; i < points.length - 1; i++) {
      final s0 = math.max(from, distances[i]);
      final s1 = math.min(to, distances[i + 1]);
      if (s1 <= s0) {
        if (distances[i] >= to) break;
        continue;
      }
      final v = math.max(0.5, (speeds[i] + speeds[i + 1]) / 2);
      final dt = (s1 - s0) / v;
      if (t + dt >= goal) return s0 + (goal - t) * v;
      t += dt;
    }
    return to;
  }
}

/// What a car looks like on the map at one moment.
@immutable
class CarPose {
  const CarPose(this.position, this.heading, this.alpha);

  final MeterPoint position;

  /// Degrees clockwise from north: the marker's rotation (flat on the map).
  final double heading;

  /// 0..1: the marker's opacity (fading in and out).
  final double alpha;
}

/// The bearing of the road a car at [at] stands on, from the lines the map
/// already draws ([lines], each a polyline in metres): the nearest segment
/// within [within] metres. Of its two directions the one nearer [prefer]
/// (the car's last known heading); with none, the line's own direction.
/// Null when no line is that close.
double? roadBearing(
  MeterPoint at,
  Iterable<List<MeterPoint>> lines, {
  double within = 20,
  double? prefer,
}) {
  double? best;
  double bestOff = within;
  for (final line in lines) {
    for (var i = 1; i < line.length; i++) {
      final a = line[i - 1];
      final ab = line[i] - a;
      final len2 = ab.dot(ab);
      if (len2 < 0.25) continue;
      final t = ((at - a).dot(ab) / len2).clamp(0.0, 1.0);
      final off = (a + ab * t - at).length;
      if (off <= bestOff) {
        bestOff = off;
        best = ab.bearing;
      }
    }
  }
  if (best == null) return null;
  if (prefer != null && shortestTurn(prefer, best).abs() > 90) {
    return (best + 180) % 360;
  }
  return best;
}

/// A free car's heading when the server sends none (owner TestFlight
/// 2026-12-10): the direction its [trail] ends in, else the road line it
/// stands on ([roadBearing] over [roads], the lines the map draws, within
/// 20 m, the direction nearer its [last] known heading). Null: unknown (the
/// car keeps its last heading, or waits hidden for one, [CarTrack]).
double? carHeading({
  required MeterPoint at,
  double? reported,
  List<MeterPoint>? trail,
  Iterable<List<MeterPoint>> roads = const [],
  double? last,
}) {
  if (reported != null) return reported;
  if (trail != null) {
    for (var i = trail.length - 1; i > 0; i--) {
      final step = trail[i] - trail[i - 1];
      if (step.length >= 0.5) return step.bearing;
    }
  }
  return roadBearing(at, roads, prefer: last);
}

/// One car on the map: where it is drawn, where it is going and how.
class CarTrack {
  CarTrack(MeterPoint start, {double? heading, required double now})
    : _path = CarPath([start]),
      _from = 0,
      _to = 0,
      _start = now,
      _seconds = 0,
      _heading = heading ?? 0,
      _shownHeading = heading ?? 0,
      _known = heading != null,
      _fadeInAt = heading != null || !hideUntilHeading ? now : double.infinity;

  /// Owner TestFlight 2026-12-10 (Södertälje): a car whose heading is not
  /// known yet (no server heading, no road line near it, not moved yet) was
  /// drawn at 0°, pointing north across an east-west street. It now stays
  /// hidden until its heading is known (a heading, a road line, or its next
  /// move), then fades in. False brings back the 0° fallback (Rule 21).
  static bool hideUntilHeading = true;

  /// A move longer than this fades to the new place.
  static const double snapMeters = 500;

  /// A free car glides straight to its next point only when the move is
  /// this short and along its heading; otherwise it holds and fades there
  /// (no sliding across blocks without a known road).
  static const double straightGlideMeters = 40;

  /// Fades last 0.3 s.
  static const double fade = 0.3;

  CarPath _path;
  double _from;
  double _to;
  double _start;
  double _seconds;
  double _heading;
  double _shownHeading;
  bool _known;
  double _fadeInAt;
  double? _fadeOutAt;
  ({MeterPoint point, double heading, bool known})? _jumpTo;
  double? _lastFrame;

  /// Whether the car's heading is known (from the server, a road line or a
  /// move).
  bool get headingKnown => _known;

  /// The car's heading when known.
  double? get knownHeading => _known ? _heading : null;

  /// Whether the car waits, hidden, for its heading.
  bool get _hidden => _fadeInAt.isInfinite;

  /// The car's heading is now [heading] (the server's, or its road's). A car
  /// that waited for it turns up already facing it and fades in.
  void setHeading(double heading, double now) {
    _heading = heading % 360;
    if (!_known) {
      _known = true;
      _shownHeading = _heading;
      if (_hidden) _fadeInAt = now;
    }
  }

  /// Drives along [road] from where the car is to [toMeters] along it, in
  /// [seconds] (the assigned driver between two GPS fixes, projected on the
  /// route; or a free car with a known road path).
  void driveAlong(CarPath road, double toMeters, double seconds, double now) {
    final here = pose(now).position;
    final from = road.project(here);
    if ((road.at(from).point - here).length > snapMeters) {
      _fadeTo(road.at(toMeters).point, road.at(toMeters).heading, now);
      return;
    }
    if (!_known) setHeading(road.at(from).heading, now);
    _path = road;
    _from = from;
    _to = math.max(from, toMeters);
    _start = now;
    _seconds = seconds;
    _jumpTo = null;
  }

  /// A free car's new reported place (no road path known): a short move
  /// along its heading glides straight; any other move holds, then fades
  /// to the new place. [heading] is the server's when it sends one.
  void moveTo(
    MeterPoint to,
    double now, {
    double? heading,
    double seconds = 5,
  }) {
    if (heading != null && !_known) setHeading(heading, now);
    final here = pose(now).position;
    final d = (to - here).length;
    if (d < 0.5) {
      if (heading != null) _heading = heading;
      return;
    }
    final along = (to - here).bearing;
    if (!_known && hideUntilHeading) {
      // Still hidden: the move gives the heading; the car turns up at its
      // new place facing it.
      _path = CarPath([to]);
      _from = _to = 0;
      _seconds = 0;
      _jumpTo = null;
      _fadeOutAt = null;
      setHeading(along, now);
      return;
    }
    final turn = shortestTurn(_heading, along).abs();
    if (d <= straightGlideMeters && turn < 35) {
      driveAlong(CarPath([here, to]), d, seconds, now);
      if (heading != null) _heading = heading;
      return;
    }
    _fadeTo(to, heading ?? along, now);
  }

  /// A server trail (the road just behind the new place, ending at it):
  /// drives it from where the car is drawn when that is within [maxOff]
  /// metres of the trail and returns true; else returns false (the caller
  /// fades the car there, [fadeTo]).
  bool followTrail(
    CarPath trail,
    double seconds,
    double now, {
    double maxOff = 30,
  }) {
    final here = pose(now).position;
    final from = trail.project(here);
    final off = (trail.at(from).point - here).length;
    if (off > maxOff) return false;
    if (!_known) setHeading(trail.at(from).heading, now);
    var road = trail;
    var start = from;
    if (off > 0.5) {
      // Merge review M2: a car beside the trail no longer jumps onto it in
      // one frame; it drives from where it is drawn and joins the trail a
      // little further on.
      final join = from + math.max(5.0, 1.5 * off);
      if (join < trail.length) {
        road = CarPath([
          here,
          for (var i = 0; i < trail.points.length; i++)
            if (trail.distances[i] >= join) trail.points[i],
        ]);
      } else {
        road = CarPath([here, trail.at(trail.length).point]);
      }
      start = 0;
    }
    _path = road;
    _from = start;
    _to = math.max(start, road.length);
    _start = now;
    _seconds = seconds;
    _jumpTo = null;
    return true;
  }

  /// Holds, fades out, and fades in at [to] (0.3 s each way).
  void fadeTo(MeterPoint to, double now, {double? heading}) =>
      _fadeTo(to, heading ?? _heading, now, known: heading != null || _known);

  void _fadeTo(MeterPoint to, double heading, double now, {bool known = true}) {
    _fadeOutAt = now;
    _jumpTo = (point: to, heading: heading, known: known);
  }

  /// Starts the car's fade-out (it is leaving the map).
  void leave(double now) => _fadeOutAt ??= now;

  /// Merge review L1: the car is in the answer again while it fades out
  /// ([leave]): it stays, fading back in from where its fade-out reached,
  /// instead of blinking out for a poll. A fade to a new place goes on.
  void stay(double now) {
    final out = _fadeOutAt;
    if (out == null || _jumpTo != null) return;
    final shown = math.min(
      ((now - _fadeInAt) / fade).clamp(0.0, 1.0),
      1 - ((now - out) / fade).clamp(0.0, 1.0),
    );
    _fadeOutAt = null;
    if (!_hidden) _fadeInAt = now - shown * fade;
  }

  /// True when nothing about the car changes any more (not driving, not
  /// fading, the drawn heading caught up): the map can stop redrawing it.
  bool settled(double now) {
    final p = pose(now);
    final driving = _to > _from && now - _start < _seconds;
    return !driving &&
        _jumpTo == null &&
        _fadeOutAt == null &&
        (p.alpha >= 1 || _hidden) &&
        shortestTurn(_shownHeading, _heading).abs() < 0.5;
  }

  /// True once a leaving car has faded out.
  bool gone(double now) =>
      _fadeOutAt != null && _jumpTo == null && now - _fadeOutAt! >= fade;

  /// Where and how to draw the car at [now] (seconds).
  CarPose pose(double now) {
    // A pending fade to a new place: out, jump, in.
    final jump = _jumpTo;
    if (jump != null && _fadeOutAt != null && now - _fadeOutAt! >= fade) {
      _path = CarPath([jump.point]);
      _from = _to = 0;
      _seconds = 0;
      _heading = _shownHeading = jump.heading;
      _jumpTo = null;
      _fadeOutAt = null;
      if (jump.known) _known = true;
      // A car still without a heading lands hidden and waits for it.
      _fadeInAt = _known || !hideUntilHeading ? now : double.infinity;
    }
    final t = _seconds <= 0 ? 1.0 : ((now - _start) / _seconds).clamp(0.0, 1.0);
    final s = _path.distanceAtTimeFraction(_from, _to, t);
    final at = _path.at(s);
    final moving = _to > _from && t < 1;
    if (moving) _heading = at.heading;
    // The drawn heading follows along the shortest angle (frame-rate
    // independent smoothing), so a car never spins or faces sideways.
    final dt = _lastFrame == null ? 1.0 : (now - _lastFrame!).clamp(0.0, 1.0);
    _lastFrame = now;
    final k = 1 - math.exp(-dt * 14);
    _shownHeading =
        (_shownHeading + shortestTurn(_shownHeading, _heading) * k) % 360;
    var alpha = ((now - _fadeInAt) / fade).clamp(0.0, 1.0);
    if (_fadeOutAt != null) {
      alpha = math.min(alpha, 1 - ((now - _fadeOutAt!) / fade).clamp(0.0, 1.0));
    }
    return CarPose(at.point, _shownHeading, alpha);
  }
}
