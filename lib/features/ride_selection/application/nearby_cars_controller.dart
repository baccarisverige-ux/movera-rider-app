import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/ride_selection/data/nearby_cars_repository.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';

/// Where one car is drawn right now.
@immutable
class NearbyCarFrame {
  const NearbyCarFrame({
    required this.key,
    required this.latitude,
    required this.longitude,
    this.heading,
    this.alpha = 1,
  });

  final String key;
  final double latitude;
  final double longitude;
  final double? heading;

  /// 0..1 while the car fades in or out (owner 2026-12-10: no popping).
  final double alpha;
}

/// The free cars around the pickup on Select ride (contract v0.5.2 §13).
///
/// Asks the server every `refreshSeconds` while [watch]ing, never two
/// requests at once, and backs off after failures (a failure keeps the cars
/// it had).
///
/// Owner 2026-12-10 (map cars): each car moves like a real car
/// ([CarTrack]): along the short road path the server sends (`path`),
/// over the refresh interval (or [glide] when set), slower in the turns;
/// without a path a short move along its heading glides straight and any
/// other move holds, then fades to the new place (never across blocks). New
/// cars fade in, gone cars fade out (0.3 s); a move of more than
/// [CarTrack.snapMeters] fades.
class NearbyCarsController extends ChangeNotifier {
  NearbyCarsController({
    required NearbyCarsSource source,
    DateTime Function()? clock,
    this.glide,
    this.roads,
  }) : _source = source,
       _clock = clock ?? DateTime.now {
    _epoch = _clock();
  }

  /// The server's `GET /rider/nearby-vehicles` (contract v0.5.2 §13).
  static NearbyCarsSource apiSource(ApiClient api) => NearbyCarsRepository(api);

  final NearbyCarsSource _source;
  final DateTime Function() _clock;

  /// The lines the map draws (the route), for the heading of a car the
  /// server sends without one ([carHeading]).
  final List<List<GeoPoint>> Function()? roads;

  /// How long a car takes to its next place; null: the refresh interval.
  final Duration? glide;
  Duration _refresh = NearbyCarsRepository.defaultRefresh;
  late final DateTime _epoch;
  MeterFrame? _frame;

  double _secs(DateTime t) => t.difference(_epoch).inMicroseconds / 1e6;

  static const double jumpMeters = CarTrack.snapMeters;

  /// A pickup moved by more than this starts over (the old cars are dropped).
  static const double newAreaMeters = 600;

  final Map<String, CarTrack> _tracks = <String, CarTrack>{};
  GeoPoint? _point;
  bool _active = false;
  bool _inFlight = false;
  bool _disposed = false;
  int _generation = 0;
  int _failures = 0;
  Timer? _next;

  bool get watching => _active;

  /// Starts (or moves) the watch to [point].
  void watch(GeoPoint point) {
    if (_disposed) return;
    final previous = _point;
    final moved =
        previous == null ||
        _meters(
              previous.latitude,
              previous.longitude,
              point.latitude,
              point.longitude,
            ) >
            30;
    if (!moved && _active) return;
    final newArea =
        previous != null &&
        _meters(
              previous.latitude,
              previous.longitude,
              point.latitude,
              point.longitude,
            ) >
            newAreaMeters;
    if (newArea && _tracks.isNotEmpty) {
      _tracks.clear();
      notifyListeners();
    }
    if (newArea || _frame == null) _frame = MeterFrame(point);
    _point = point;
    if (moved) _generation++;
    _active = true;
    _fetchSoon(now: newArea);
  }

  /// Runs for [NearbyCarsRepository.minRefresh] after each request: while
  /// it runs, a new ask waits for it (a Timer, so it follows the test clock).
  Timer? _spacing;
  bool _waitingForSpacing = false;

  /// G31 phone run 1 (route-picker -> select-ride: nearby-vehicles read
  /// twice within 4 s) and G34 load: a pause / resume (a sheet or page
  /// covering the screen, the app going away and back, the map parked) or
  /// a small pickup move asks again, but never sooner than
  /// [NearbyCarsRepository.minRefresh] after the last request. Only a new
  /// area ([now]) is asked at once.
  void _fetchSoon({bool now = false}) {
    if (now || _spacing == null) {
      unawaited(_fetch());
      return;
    }
    if (_inFlight) return;
    _next?.cancel();
    _next = null;
    _waitingForSpacing = true;
  }

  void _startSpacing() {
    _spacing?.cancel();
    _spacing = Timer(NearbyCarsRepository.minRefresh, () {
      _spacing = null;
      if (_waitingForSpacing) {
        _waitingForSpacing = false;
        unawaited(_fetch());
      }
    });
  }

  /// Stops asking (the screen is covered or leaving); the cars stay drawn.
  void pause() {
    _active = false;
    _next?.cancel();
    _next = null;
    _waitingForSpacing = false;
  }

  /// Asks again at once after a [pause].
  void resume() {
    if (_disposed || _active || _point == null) return;
    _active = true;
    _fetchSoon();
  }

  Future<void> _fetch() async {
    _next?.cancel();
    _next = null;
    final point = _point;
    if (_inFlight || !_active || _disposed || point == null) return;
    _inFlight = true;
    _waitingForSpacing = false;
    _startSpacing();
    final generation = _generation;
    var wait = NearbyCarsRepository.defaultRefresh;
    try {
      final answer = await _source.near(point);
      if (_disposed) return;
      if (generation == _generation) {
        _refresh = answer.refresh;
        _apply(answer.cars);
        _failures = 0;
      }
      wait = answer.refresh;
    } catch (error) {
      if (_disposed) return;
      _failures += 1;
      if (_failures == 1) {
        AppLog.warning(
          'select_ride.nearby_cars_failed',
          extra: {'error': '$error'},
        );
      }
      wait = Duration(seconds: math.min(30, 5 * _failures));
    } finally {
      _inFlight = false;
    }
    if (_disposed || !_active) return;
    // The pickup moved while this answer was on its way: ask for the new
    // place soon (at least minRefresh after the last request).
    if (generation != _generation) {
      if (_spacing == null) {
        wait = Duration.zero;
      } else {
        _waitingForSpacing = true;
        return;
      }
    }
    _next = Timer(wait, () => unawaited(_fetch()));
  }

  void _apply(List<NearbyCar> cars) {
    final frame = _frame ??= MeterFrame(
      GeoPoint(cars.first.latitude, cars.first.longitude),
    );
    final now = _secs(_clock());
    final seconds = ((glide ?? _refresh).inMicroseconds / 1e6).clamp(0.3, 30.0);
    final lines = [
      for (final line in roads?.call() ?? const <List<GeoPoint>>[])
        if (line.length > 1) [for (final p in line) frame.toMeters(p)],
    ];
    final keys = <String>{};
    for (final car in cars) {
      keys.add(car.key);
      final to = frame.toMeters(GeoPoint(car.latitude, car.longitude));
      final track = _tracks[car.key];
      final trail = car.trail;
      final trailMeters = trail == null
          ? null
          : [for (final p in trail) frame.toMeters(p)];
      // Owner TestFlight 2026-12-10: no server heading is never 0° (north);
      // the trail's or the drawn road's direction, else unknown.
      final heading = carHeading(
        at: to,
        reported: car.heading,
        trail: trailMeters,
        roads: lines,
        last: track?.knownHeading,
      );
      if (track == null) {
        _tracks[car.key] = CarTrack(to, heading: heading, now: now);
        continue;
      }
      // Merge review L1: back in the answer while fading out: it stays.
      track.stay(now);
      if (trailMeters != null) {
        // The server's trail ends at the new place: driven when the car is
        // drawn within 30 m of it, else the car fades there.
        final road = CarPath(trailMeters);
        if (!track.followTrail(road, seconds, now)) {
          track.fadeTo(to, now, heading: heading);
        }
      } else {
        track.moveTo(to, now, heading: heading, seconds: seconds);
      }
    }
    for (final entry in _tracks.entries) {
      if (!keys.contains(entry.key)) entry.value.leave(now);
    }
    notifyListeners();
  }

  /// The cars where they are drawn at [now] (defaults to the clock), with
  /// their heading (the marker's rotation) and opacity.
  List<NearbyCarFrame> frames([DateTime? now]) {
    final at = _secs(now ?? _clock());
    _tracks.removeWhere((_, track) => track.gone(at));
    final frame = _frame;
    if (frame == null) return const [];
    return [
      for (final entry in _tracks.entries)
        () {
          final pose = entry.value.pose(at);
          final p = frame.toGeo(pose.position);
          return NearbyCarFrame(
            key: entry.key,
            latitude: p.latitude,
            longitude: p.longitude,
            heading: pose.heading,
            alpha: pose.alpha,
          );
        }(),
    ];
  }

  /// Whether any car still moves, turns or fades.
  bool gliding([DateTime? now]) {
    final at = _secs(now ?? _clock());
    for (final track in _tracks.values) {
      if (!track.settled(at)) return true;
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    _next = null;
    _spacing?.cancel();
    _spacing = null;
    super.dispose();
  }

  static double _meters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  // Kept (Rule 21): the heading from movement now comes from [CarTrack].
  // ignore: unused_element
  static double _bearing(double lat1, double lng1, double lat2, double lng2) {
    double rad(double d) => d * math.pi / 180;
    final y = math.sin(rad(lng2 - lng1)) * math.cos(rad(lat2));
    final x =
        math.cos(rad(lat1)) * math.sin(rad(lat2)) -
        math.sin(rad(lat1)) * math.cos(rad(lat2)) * math.cos(rad(lng2 - lng1));
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }
}
