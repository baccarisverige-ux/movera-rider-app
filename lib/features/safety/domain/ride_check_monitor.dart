import 'dart:math' as math;

import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';

/// One live position of the car during the trip.
class RideCheckSample {
  const RideCheckSample({
    required this.point,
    required this.at,
    this.etaSeconds,
    this.inTraffic = false,
  });

  final GeoPoint point;

  /// When the fix was taken (not when it arrived).
  final DateTime at;

  /// Seconds left to the drop-off, when the server says.
  final int? etaSeconds;

  /// Slow traffic or a queue the car is in; a stop in traffic is not a
  /// long stop.
  final bool inTraffic;
}

/// The trip as booked: where Ride check expects the car to go and stop.
class RideCheckPlan {
  const RideCheckPlan({
    required this.pickup,
    required this.destination,
    this.stops = const [],
    this.destinationLabel,
  });

  final GeoPoint pickup;
  final GeoPoint destination;
  final List<GeoPoint> stops;
  final String? destinationLabel;

  List<GeoPoint> get plannedStops => [pickup, ...stops, destination];
}

class RideCheckDetection {
  const RideCheckDetection(this.trigger, this.reason);

  final RideCheckTrigger trigger;
  final RideCheckReason reason;
}

/// Watches one trip and says when a Ride check trigger is met (RC1). Each
/// trigger fires at most once per trip. Pure: positions and times come in,
/// nothing is read from the clock.
class RideCheckMonitor {
  RideCheckMonitor({required this.settings, required RideCheckPlan plan})
    : _plan = plan;

  /// A car that moved less than this is standing still.
  static const stillRadiusMeters = 25.0;

  /// A stop this close to the pickup is a planned stop, not a long stop.
  static const plannedStopRadiusMeters = 150.0;

  /// The same for a stop on the route and the drop-off (contract 0.18.233,
  /// `detection.long_stop`: the car waits where there is room).
  static const dropoffRadiusMeters = 300.0;

  /// Faster than this on the way to the newest position: the car was driving.
  static const movingMps = 2.0;

  /// Two positions this far apart in time, both off the route, are a car
  /// off the route; one alone can be a wrong position.
  static const offRouteConfirm = Duration(seconds: 10);

  /// Faster than this between two fixes is a GPS jump, not driving.
  static const plausibleSpeedMps = 60.0;

  /// Possible crash: from at least 30 km/h to standing still, braking at
  /// least this hard.
  static const crashFromSpeedMps = 8.3;
  static const crashToSpeedMps = 1.5;
  static const crashDecelerationMps2 = 4.0;

  /// "Longer than expected" also needs the trip to run this much over, so a
  /// short hop that takes two extra minutes is not flagged.
  static const minimumExtraDelay = Duration(minutes: 3);

  /// The trip's time budget is taken from the ETAs of its first minute.
  /// The first sample can still carry the ETA to the pickup, so a later
  /// one in that minute can raise it (rider-r3-3).
  static const budgetWindow = Duration(minutes: 1);

  RideCheckTriggerSettings settings;
  RideCheckPlan _plan;
  RideCheckPlan get plan => _plan;

  List<GeoPoint>? _route;
  final Set<RideCheckTrigger> _fired = {};
  RideCheckSample? _previous;
  double? _previousSpeed;
  Duration? _previousGap;
  GeoPoint? _stillAt;
  DateTime? _stillSince;

  /// The newest position came from a moving car: positions that stop now
  /// (a tunnel) say nothing about standing still.
  bool _lastMoving = false;
  DateTime? _offRouteSince;
  DateTime? _tripStartedAt;
  int? _expectedSeconds;

  bool hasFired(RideCheckTrigger trigger) => _fired.contains(trigger);

  /// The road route the trip is expected to follow. Off-route distance is
  /// only measured against a real road route, never a straight line.
  /// The planned route the off-route check follows (null until set).
  List<GeoPoint>? get plannedRoute => _route;

  void setPlannedRoute(List<GeoPoint> points, {bool replace = false}) {
    if (points.length < 2) return;
    if (_route != null && !replace) return;
    _route = List.unmodifiable(points);
    _offRouteSince = null;
  }

  /// The rider changed the route: new stops and drop-off, and the time and
  /// route expectations start again from here.
  void replan(RideCheckPlan plan) {
    _plan = plan;
    _route = null;
    _offRouteSince = null;
    _tripStartedAt = null;
    _expectedSeconds = null;
  }

  RideCheckDetection? addSample(RideCheckSample sample) {
    final previous = _previous;
    if (previous != null && !sample.at.isAfter(previous.at)) return null;
    // rider-r3-4: a fix faster than a car can go from the last one is a
    // GPS jump. It is dropped whole (no stop-clock reset, no off-route
    // hit). After two dropped in a row the kept fix is taken to be the odd
    // one, so the next fix stands.
    if (previous != null && _isJump(previous, sample) && _jumps < 2) {
      _jumps++;
      return null;
    }
    _jumps = 0;
    _previous = sample;
    _tripStartedAt ??= sample.at;
    _budget(sample);
    _lastMoving = previous != null && _speed(previous, sample) >= movingMps;

    double? speed;
    Duration? gap;
    if (previous != null) {
      gap = sample.at.difference(previous.at);
      final seconds = gap.inMilliseconds / 1000;
      if (seconds >= 0.5 && seconds <= 10) {
        final candidate = _meters(previous.point, sample.point) / seconds;
        if (candidate <= plausibleSpeedMps) speed = candidate;
      }
    }

    final detection =
        _crash(speed, gap) ??
        _longStop(sample) ??
        _offRoute(sample) ??
        _tooLong(sample);
    _previousSpeed = speed;
    _previousGap = gap;
    return detection;
  }

  /// The most an old end position adds to admin's distance: 5 km.
  static const double oldPositionMaxMeters = 5000;

  /// The driver finished the trip at [end]: more than admin's
  /// `finishFarFromDropoffKm` from the drop-off is a Ride check. [age] is how
  /// old that position is: the car may have driven 1 km more towards the
  /// drop-off in each minute since (contract 0.18.233, `dropped_far`), never
  /// more than [oldPositionMaxMeters] in all (as the server and the driver
  /// app).
  RideCheckDetection? tripEnded(GeoPoint end, {Duration age = Duration.zero}) {
    if (!_canFire(RideCheckTrigger.droppedFar)) return null;
    final meters = _meters(end, _plan.destination);
    final sinceThen = age.isNegative
        ? 0.0
        : math.min(age.inSeconds / 60 * 1000, oldPositionMaxMeters);
    if (!settings.finishedFarFromDropoff(meters - sinceThen)) return null;
    return _fire(
      RideCheckTrigger.droppedFar,
      RideCheckReason(
        distanceMeters: meters,
        destinationLabel: _plan.destinationLabel,
      ),
    );
  }

  RideCheckDetection? _crash(double? speed, Duration? gap) {
    if (!_canFire(RideCheckTrigger.possibleCrash)) return null;
    final before = _previousSpeed;
    final beforeGap = _previousGap;
    if (speed == null || before == null || gap == null || beforeGap == null) {
      return null;
    }
    if (before < crashFromSpeedMps || speed > crashToSpeedMps) return null;
    // The two speeds are averages over their gaps; their midpoints are this
    // far apart.
    final seconds = (gap.inMilliseconds + beforeGap.inMilliseconds) / 2000;
    if (seconds <= 0) return null;
    if ((before - speed) / seconds < crashDecelerationMps2) return null;
    return _fire(RideCheckTrigger.possibleCrash, const RideCheckReason());
  }

  RideCheckDetection? _longStop(RideCheckSample sample) {
    final anchor = _stillAt;
    if (anchor == null ||
        sample.inTraffic ||
        _meters(anchor, sample.point) > stillRadiusMeters) {
      _stillAt = sample.point;
      _stillSince = sample.at;
      return null;
    }
    return _stoppedFor(anchor, sample.at.difference(_stillSince!));
  }

  /// rider-u56: the app's own live feed was down and is back at [now].
  /// The car was not watched meanwhile, so the stop clock starts again
  /// here instead of counting the outage as a stop.
  void feedResumed(DateTime now) {
    if (_stillSince == null) return;
    if (now.isAfter(_stillSince!)) _stillSince = now;
  }

  /// Checks the long stop again without a new position (the zone's numbers
  /// can come late). Standing time ends at the time of the newest position:
  /// it never grows on the clock alone, because a car whose phone lost the
  /// network at a red light drives on unseen. The server asks when it knows.
  RideCheckDetection? checkStill() {
    final last = _previous;
    final anchor = _stillAt;
    final since = _stillSince;
    if (last == null || anchor == null || since == null) return null;
    if (last.inTraffic || _lastMoving) return null;
    return _stoppedFor(anchor, last.at.difference(since));
  }

  RideCheckDetection? _stoppedFor(GeoPoint anchor, Duration still) {
    if (!_canFire(RideCheckTrigger.longStop)) return null;
    if (!settings.isLongStop(still)) return null;
    final planned =
        _meters(_plan.pickup, anchor) <= plannedStopRadiusMeters ||
        [
          ..._plan.stops,
          _plan.destination,
        ].any((stop) => _meters(stop, anchor) <= dropoffRadiusMeters);
    if (planned) return null;
    return _fire(
      RideCheckTrigger.longStop,
      RideCheckReason(stoppedMinutes: still.inMinutes),
    );
  }

  RideCheckDetection? _offRoute(RideCheckSample sample) {
    final route = _route;
    if (route == null || !_canFire(RideCheckTrigger.offRoute)) return null;
    final off = distanceToPolyline(sample.point, route);
    if (off <= settings.offRouteKm * 1000) {
      _offRouteSince = null;
      return null;
    }
    final since = _offRouteSince ??= sample.at;
    if (sample.at.difference(since) < offRouteConfirm) return null;
    return _fire(
      RideCheckTrigger.offRoute,
      RideCheckReason(distanceMeters: off),
    );
  }

  RideCheckDetection? _tooLong(RideCheckSample sample) {
    if (!settings.longerEnabled || hasFired(RideCheckTrigger.offRoute)) {
      return null;
    }
    final started = _tripStartedAt;
    final expected = _expectedSeconds ?? _straightLineSeconds();
    if (started == null || expected <= 0) return null;
    final elapsed = sample.at.difference(started);
    final limit = expected * (1 + settings.longerThanExpectedPercent / 100);
    if (elapsed.inSeconds < limit) return null;
    if (elapsed - Duration(seconds: expected) < minimumExtraDelay) return null;
    final percent = ((elapsed.inSeconds / expected - 1) * 100).round();
    return _fire(
      RideCheckTrigger.offRoute,
      RideCheckReason(longerPercent: percent),
    );
  }

  /// rider-r3-3: a missing or non-positive ETA is unknown (the straight
  /// line stands in), never a budget of 0.
  void _budget(RideCheckSample sample) {
    final eta = sample.etaSeconds;
    final started = _tripStartedAt;
    if (eta == null || eta <= 0 || started == null) return;
    final elapsed = sample.at.difference(started);
    if (elapsed > budgetWindow) return;
    final candidate = elapsed.inSeconds + eta;
    final current = _expectedSeconds;
    if (current == null || candidate > current) _expectedSeconds = candidate;
  }

  int _straightLineSeconds() {
    var meters = 0.0;
    final stops = _plan.plannedStops;
    for (var i = 1; i < stops.length; i++) {
      meters += _meters(stops[i - 1], stops[i]);
    }
    return GeoDistance.urbanSecondsForDistance(meters);
  }

  int _jumps = 0;

  bool _isJump(RideCheckSample previous, RideCheckSample sample) {
    final seconds = sample.at.difference(previous.at).inMilliseconds / 1000;
    if (seconds < 0.5) return false;
    return _meters(previous.point, sample.point) / seconds > plausibleSpeedMps;
  }

  double _speed(RideCheckSample from, RideCheckSample to) =>
      _meters(from.point, to.point) /
      (to.at.difference(from.at).inMilliseconds / 1000);

  bool _canFire(RideCheckTrigger trigger) =>
      settings.isOn(trigger) && !_fired.contains(trigger);

  RideCheckDetection _fire(RideCheckTrigger trigger, RideCheckReason reason) {
    _fired.add(trigger);
    return RideCheckDetection(trigger, reason);
  }
}

double _meters(GeoPoint a, GeoPoint b) =>
    GeoDistance.metersBetween(a.latitude, a.longitude, b.latitude, b.longitude);

/// Shortest distance in metres from [point] to the line through [route].
double distanceToPolyline(GeoPoint point, List<GeoPoint> route) {
  if (route.isEmpty) return double.infinity;
  if (route.length == 1) return _meters(point, route.first);
  // A local flat projection around [point] is exact enough at city scale.
  const earth = 6371000.0;
  final latRad = point.latitude * math.pi / 180;
  math.Point<double> project(GeoPoint p) => math.Point(
    (p.longitude - point.longitude) * math.pi / 180 * earth * math.cos(latRad),
    (p.latitude - point.latitude) * math.pi / 180 * earth,
  );
  var best = double.infinity;
  for (var i = 1; i < route.length; i++) {
    final a = project(route[i - 1]);
    final b = project(route[i]);
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final length = dx * dx + dy * dy;
    final t = length == 0
        ? 0.0
        : ((-a.x * dx - a.y * dy) / length).clamp(0.0, 1.0);
    final x = a.x + dx * t;
    final y = a.y + dy * t;
    best = math.min(best, math.sqrt(x * x + y * y));
  }
  return best;
}
