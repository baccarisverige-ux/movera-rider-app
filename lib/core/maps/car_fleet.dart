import 'dart:async';

import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';

/// One car of an answer: its key, place, the server's heading (if any)
/// and road trail (if any).
typedef FleetCar = ({
  String key,
  GeoPoint at,
  double? heading,
  List<GeoPoint>? trail,
});

/// Where one car is drawn now.
typedef FleetPose = ({String key, GeoPoint at, CarPose pose});

/// Owner 2026-12-10 (map cars): the free cars of one map, moving like real
/// cars ([CarTrack]) between the answers the screen already reads (no
/// request of its own). Each answer moves the cars over the time since the
/// one before: along the server's trail when it sends one, else a short
/// glide along the heading or a hold and fade; new cars fade in, gone cars
/// fade out, a car back in time stays.
///
/// While anything moves, [onFrame] runs about 30 times a second (the
/// screen redraws the markers); then a quiet 1 s timer only keeps the
/// motion clock counting, so the next move spreads over the real time
/// between answers (merge review M1: the clock used to stop with the
/// ticker, and every move ran in about 1 s, then stood still). The clock
/// is Timer-driven, so widget tests on the fake clock see the same motion.
class CarFleet {
  CarFleet({
    required this.onFrame,
    this.roads,
    this.firstMoveSeconds = 5,
    this.maxMoveSeconds = 20,
  });

  /// Redraw the cars ([poses]).
  final void Function() onFrame;

  /// The lines the map draws (a route), for the heading of a car the server
  /// sends without one ([carHeading]).
  final List<List<GeoPoint>> Function()? roads;

  /// A move's length when there was no answer before.
  final double firstMoveSeconds;

  /// The longest a move lasts (a late answer after a pause).
  final double maxMoveSeconds;

  static const Duration frameEvery = Duration(milliseconds: 33);
  static const Duration idleEvery = Duration(seconds: 1);

  final Map<String, CarTrack> _tracks = <String, CarTrack>{};
  MeterFrame? _frame;
  double _time = 0;
  double? _lastFeed;
  Timer? _ticker;
  Timer? _idle;
  bool _disposed = false;

  /// The motion clock, in seconds.
  double get time => _time;

  /// Whether any car is on the map (or fading).
  bool get isEmpty => _tracks.isEmpty;

  /// A new answer of [cars]; [origin] places the metre frame when none is
  /// set yet (else the first car).
  void feed(Iterable<FleetCar> cars, {GeoPoint? origin}) {
    if (_disposed) return;
    final list = cars.toList();
    if (list.isEmpty && _tracks.isEmpty) return;
    final frame = _frame ??= MeterFrame(origin ?? list.first.at);
    final last = _lastFeed;
    _lastFeed = _time;
    final seconds = last == null
        ? firstMoveSeconds
        : (_time - last).clamp(1.0, maxMoveSeconds);
    final lines = [
      for (final line in roads?.call() ?? const <List<GeoPoint>>[])
        if (line.length > 1) [for (final p in line) frame.toMeters(p)],
    ];
    final keys = <String>{};
    for (final car in list) {
      keys.add(car.key);
      final to = frame.toMeters(car.at);
      final track = _tracks[car.key];
      final trail = car.trail;
      final trailMeters = trail == null
          ? null
          : [for (final p in trail) frame.toMeters(p)];
      // Owner TestFlight 2026-12-10: no server heading is never 0° (north).
      final heading = carHeading(
        at: to,
        reported: car.heading,
        trail: trailMeters,
        roads: lines,
        last: track?.knownHeading,
      );
      if (track == null) {
        _tracks[car.key] = CarTrack(to, heading: heading, now: _time);
        continue;
      }
      track.stay(_time);
      if (trailMeters != null) {
        // The server's trail ends at the new place: driven when the car is
        // drawn within 30 m of it, else the car fades there.
        if (!track.followTrail(CarPath(trailMeters), seconds, _time)) {
          track.fadeTo(to, _time, heading: heading);
        }
      } else {
        track.moveTo(to, _time, heading: heading, seconds: seconds);
      }
    }
    for (final entry in _tracks.entries) {
      if (!keys.contains(entry.key)) entry.value.leave(_time);
    }
    _run();
  }

  /// The cars where they are drawn now.
  List<FleetPose> poses() {
    final frame = _frame;
    if (frame == null) return const [];
    _tracks.removeWhere((_, car) => car.gone(_time));
    return [
      for (final entry in _tracks.entries)
        () {
          final pose = entry.value.pose(_time);
          return (key: entry.key, at: frame.toGeo(pose.position), pose: pose);
        }(),
    ];
  }

  /// Whether every car stands still (nothing to redraw).
  bool get settled => _tracks.values.every((car) => car.settled(_time));

  void _run() {
    _idle?.cancel();
    _idle = null;
    _ticker ??= Timer.periodic(frameEvery, (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      _time += frameEvery.inMicroseconds / 1e6;
      _tracks.removeWhere((_, car) => car.gone(_time));
      onFrame();
      if (settled) {
        timer.cancel();
        _ticker = null;
        if (_tracks.isNotEmpty) {
          _idle = Timer.periodic(idleEvery, (_) {
            _time += idleEvery.inMicroseconds / 1e6;
          });
        }
      }
    });
    onFrame();
  }

  /// Drops every car at once (the screen left its area).
  void clear() {
    _tracks.clear();
    _frame = null;
    _lastFeed = null;
    _ticker?.cancel();
    _ticker = null;
    _idle?.cancel();
    _idle = null;
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}
