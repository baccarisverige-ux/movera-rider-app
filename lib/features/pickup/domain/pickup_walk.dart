import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The way to walk to a pickup, as the server answers it (contract
/// 0.18.257). The minutes are the server's, never worked out in the app.
class PickupWalkRoute {
  const PickupWalkRoute({required this.points, required this.minutes});

  /// From the rider to the pickup.
  final List<LatLng> points;
  final int minutes;
}

/// The pickup zone's setting (admin): the way to walk on or off, and the
/// longest distance it is shown for.
class PickupWalkSettings {
  const PickupWalkSettings({required this.on, required this.maxMeters});

  static const off = PickupWalkSettings(on: false, maxMeters: 0);

  final bool on;
  final int maxMeters;
}

/// Where Set pickup gets the way to walk. Without one (or with the zone's
/// setting off, or no answer) the screen shows no line and no minutes.
abstract interface class PickupWalk {
  Future<PickupWalkSettings> settingsAt(LatLng pickup);

  /// Null: no way to walk is known.
  Future<PickupWalkRoute?> route({required LatLng from, required LatLng to});
}
