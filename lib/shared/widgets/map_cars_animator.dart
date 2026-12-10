import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Offset;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

/// Owner 2026-12-10 (map cars): free cars on a map that move like real
/// cars ([CarTrack]) between the answers the screen already reads (no
/// request of its own). Each answer moves the cars: along the server's road
/// path when it sends one, else a short glide along the heading or a hold
/// and fade; new cars fade in, gone cars fade out. While anything moves the
/// markers are rebuilt about 30 times a second, then the ticker stops.
///
/// The motion clock advances with the ticker, so tests on the fake clock
/// see the same motion as a phone.
class MapCarsAnimator {
  MapCarsAnimator({this.idPrefix = 'map-car-', this.roads});

  final String idPrefix;

  /// The lines the map draws (a route), for the heading of a car the server
  /// sends without one ([carHeading]).
  final List<List<GeoPoint>> Function()? roads;

  /// The cars as map markers (top-view car, flat, rotation, opacity).
  final ValueNotifier<Set<Marker>> markers = ValueNotifier(const <Marker>{});

  final Map<String, CarTrack> _cars = <String, CarTrack>{};
  MeterFrame? _frame;
  double _time = 0;
  double? _lastFeed;
  Timer? _ticker;
  BitmapDescriptor? _icon;
  bool _disposed = false;

  /// A new answer of cars.
  void feed(List<NearbyCar> cars) {
    if (_disposed) return;
    unawaited(_loadIcon());
    if (cars.isEmpty && _cars.isEmpty) return;
    final frame = _frame ??= MeterFrame(
      GeoPoint(cars.first.latitude, cars.first.longitude),
    );
    final last = _lastFeed;
    _lastFeed = _time;
    final seconds = last == null ? 5.0 : (_time - last).clamp(1.0, 20.0);
    final lines = [
      for (final line in roads?.call() ?? const <List<GeoPoint>>[])
        if (line.length > 1) [for (final p in line) frame.toMeters(p)],
    ];
    final keys = <String>{};
    for (final car in cars) {
      keys.add(car.key);
      final to = frame.toMeters(GeoPoint(car.latitude, car.longitude));
      final track = _cars[car.key];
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
        _cars[car.key] = CarTrack(to, heading: heading, now: _time);
        continue;
      }
      if (trailMeters != null) {
        // The server's trail ends at the new place: driven when the car is
        // drawn within 30 m of it, else the car fades there.
        final road = CarPath(trailMeters);
        if (!track.followTrail(road, seconds, _time)) {
          track.fadeTo(to, _time, heading: heading);
        }
      } else {
        track.moveTo(to, _time, heading: heading, seconds: seconds);
      }
    }
    for (final entry in _cars.entries) {
      if (!keys.contains(entry.key)) entry.value.leave(_time);
    }
    _start();
  }

  /// Drops every car at once (the screen left its area).
  void clear() {
    _cars.clear();
    _frame = null;
    _lastFeed = null;
    markers.value = const <Marker>{};
  }

  Future<void> _loadIcon() async {
    if (_icon != null) return;
    try {
      _icon = await NearbyCarMarker.top();
      if (!_disposed) _paint();
    } catch (_) {
      // No picture: no cars drawn (the map stays as it was).
    }
  }

  void _start() {
    _ticker ??= Timer.periodic(const Duration(milliseconds: 33), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      _time += 0.033;
      _cars.removeWhere((_, car) => car.gone(_time));
      _paint();
      if (_cars.values.every((car) => car.settled(_time))) {
        timer.cancel();
        _ticker = null;
      }
    });
    _paint();
  }

  void _paint() {
    final icon = _icon;
    final frame = _frame;
    if (icon == null || frame == null) return;
    markers.value = {
      for (final entry in _cars.entries)
        () {
          final pose = entry.value.pose(_time);
          final at = frame.toGeo(pose.position);
          final look = MoveraVehicleMarker.look(
            icon,
            pose.heading,
            onReady: _paint,
          );
          return Marker(
            markerId: MarkerId('$idPrefix${entry.key}'),
            position: LatLng(at.latitude, at.longitude),
            icon: look.icon ?? icon,
            rotation: look.rotation,
            alpha: pose.alpha,
            flat: true,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 1,
            consumeTapEvents: true,
          );
        }(),
    };
  }

  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _ticker = null;
    markers.dispose();
  }
}
