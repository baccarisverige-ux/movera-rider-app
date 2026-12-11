import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Offset;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/car_fleet.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

/// Owner 2026-12-10 (map cars): free cars on a map that move like real
/// cars ([CarTrack]) between the answers the screen already reads (no
/// request of its own). Each answer moves the cars: along the server's road
/// path when it sends one, else a short glide along the heading or a hold
/// and fade; new cars fade in, gone cars fade out. While anything moves the
/// markers are rebuilt about 30 times a second ([CarFleet]).
///
/// The motion clock is Timer-driven, so tests on the fake clock see the
/// same motion as a phone.
class MapCarsAnimator {
  MapCarsAnimator({this.idPrefix = 'map-car-', this.roads});

  final String idPrefix;

  /// The lines the map draws (a route), for the heading of a car the server
  /// sends without one ([carHeading]).
  final List<List<GeoPoint>> Function()? roads;

  /// The cars as map markers (top-view car, flat, rotation, opacity).
  final ValueNotifier<Set<Marker>> markers = ValueNotifier(const <Marker>{});

  /// The cars' motion (merge review M1: each move spreads over the time
  /// between answers, [CarFleet]).
  late final CarFleet _fleet = CarFleet(onFrame: _paint, roads: roads);
  BitmapDescriptor? _icon;
  bool _disposed = false;

  /// A new answer of cars.
  void feed(List<NearbyCar> cars) {
    if (_disposed) return;
    unawaited(_loadIcon());
    _fleet.feed([
      for (final car in cars)
        (
          key: car.key,
          at: GeoPoint(car.latitude, car.longitude),
          heading: car.heading,
          trail: car.trail,
        ),
    ]);
  }

  /// Drops every car at once (the screen left its area).
  void clear() {
    _fleet.clear();
    markers.value = const <Marker>{};
  }

  Future<void> _loadIcon() async {
    if (_icon != null) return;
    try {
      _icon = await NearbyCarMarker.top();
      if (!_disposed) _paint();
    } catch (_) {
      // No picture: no cars drawn this time (the next answer asks again).
    }
  }

  void _paint() {
    final icon = _icon;
    if (icon == null || _disposed) return;
    markers.value = {
      for (final car in _fleet.poses())
        () {
          final look = MoveraVehicleMarker.look(
            icon,
            car.pose.heading,
            onReady: _paint,
          );
          return Marker(
            markerId: MarkerId('$idPrefix${car.key}'),
            position: LatLng(car.at.latitude, car.at.longitude),
            icon: look.icon ?? icon,
            rotation: look.rotation,
            alpha: car.pose.alpha,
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
    _fleet.dispose();
    markers.dispose();
  }
}
