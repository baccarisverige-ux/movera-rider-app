import 'dart:math' as math;

import 'package:movera_rider/core/maps/geo_point.dart';

/// What Choose your ride priced for a place: the road metres
/// (`Quote.tripMeters`), the straight metres of that trip and its start.
class PlaceRoad {
  const PlaceRoad({
    required this.roadMeters,
    required this.straightMeters,
    required this.from,
  });

  final int roadMeters;
  final int straightMeters;
  final GeoPoint from;
}

/// Plan your ride step 5b (Fable 2026-12-06): fixed constants, no admin
/// setting (Rule 0: the rows only show an approximate km).
abstract final class ApproxRoadKm {
  /// Here this close to the priced start: the priced road km itself.
  static const double nearFromMeters = 500;

  /// A ratio is only trusted from a trip at least this long (straight)...
  static const int minStraightMeters = 300;

  /// ...and between these (road is never shorter than straight).
  static const double minRatio = 1.0;
  static const double maxRatio = 3.0;
}

/// Straight-line metres between two points (haversine, R 6371 km).
double straightMetersBetween(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return r * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
}

/// The approximate road km from [here] to [place]:
/// - here within 500 m of where [saved] was priced from: its road km;
/// - else, with a trusted ratio (road / straight): straight x ratio;
/// - else (nothing saved, or a ratio not trusted): straight km;
/// - null without both points.
double? approxRoadKm({
  required GeoPoint? here,
  required GeoPoint? place,
  PlaceRoad? saved,
}) {
  if (here == null || place == null) return null;
  final straight = straightMetersBetween(here, place);
  if (saved != null && saved.roadMeters > 0) {
    if (straightMetersBetween(here, saved.from) <=
        ApproxRoadKm.nearFromMeters) {
      return saved.roadMeters / 1000;
    }
    if (saved.straightMeters >= ApproxRoadKm.minStraightMeters) {
      final ratio = saved.roadMeters / saved.straightMeters;
      if (ratio >= ApproxRoadKm.minRatio && ratio <= ApproxRoadKm.maxRatio) {
        return straight * ratio / 1000;
      }
    }
  }
  return straight / 1000;
}
