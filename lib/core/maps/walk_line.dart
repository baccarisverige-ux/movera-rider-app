import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';

/// The way to walk on the map: a white line with short green dashes. The
/// dashes are lines of their own, so they look the same on iPhone, Android
/// and the web (the maps plugin's own dashes do not).
Set<Polyline> walkLines(List<LatLng> way, double zoom) {
  // Owner 2026-12-01: never a straight line for a way that is not known.
  if (!isRoadLine(way)) return const <Polyline>{};
  final meters = [
    for (var i = 1; i < way.length; i++)
      GeoDistance.metersBetween(
        way[i - 1].latitude,
        way[i - 1].longitude,
        way[i].latitude,
        way[i].longitude,
      ),
  ];
  final total = meters.fold<double>(0, (a, b) => a + b);
  if (total <= 0) return const <Polyline>{};
  final perPoint =
      156543.03392 *
      math.cos(way.first.latitude * math.pi / 180) /
      math.pow(2, zoom);
  // At most 100 dashes, also for a long way seen from far.
  final step = math.max(_dashEvery * perPoint, total / 100);
  final dash = step * _dash / _dashEvery;

  final dashes = <List<LatLng>>[];
  for (var from = 0.0; from < total; from += step) {
    dashes.add(_piece(way, meters, from, math.min(from + dash, total)));
  }
  return {
    Polyline(
      polylineId: const PolylineId('walk'),
      points: way,
      width: 8,
      color: Colors.white,
      jointType: JointType.round,
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      zIndex: 1,
    ),
    for (final (i, points) in dashes.indexed)
      Polyline(
        polylineId: PolylineId('walk-$i'),
        points: points,
        width: 5,
        color: const Color(0xFF28704A),
        jointType: JointType.round,
        zIndex: 2,
      ),
  };
}

const double _dash = 12;
const double _dashEvery = 17;

/// The part of [way] between two distances from its start.
List<LatLng> _piece(
  List<LatLng> way,
  List<double> meters,
  double from,
  double to,
) {
  final out = <LatLng>[];
  var start = 0.0;
  for (var i = 0; i < meters.length; i++) {
    final end = start + meters[i];
    if (meters[i] > 0 && end >= from && start <= to) {
      LatLng on(double at) {
        final t = ((at - start) / meters[i]).clamp(0.0, 1.0);
        final a = way[i], b = way[i + 1];
        return LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }

      if (out.isEmpty) out.add(on(from));
      out.add(on(to));
    }
    start = end;
  }
  return out;
}
