import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformViewCreatedCallback;
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

import 'fake_maps_platform.dart';

/// A [FakeMapsPlatform] whose view paints what the app hands the map: its
/// polylines (casing and line, in z order) and its markers, fitted to the
/// view, on a plain map-coloured ground. Screenshots only: it shows the
/// route the app drew, not Google's map tiles.
class RouteSketchMapsPlatform extends FakeMapsPlatform {
  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) {
    super.buildViewWithConfiguration(
      creationId,
      onPlatformViewCreated,
      widgetConfiguration: widgetConfiguration,
      mapConfiguration: mapConfiguration,
      mapObjects: mapObjects,
    );
    return SizedBox.expand(
      child: CustomPaint(painter: _RouteSketch(mapObjects)),
    );
  }
}

class _RouteSketch extends CustomPainter {
  _RouteSketch(this.objects);

  final MapObjects objects;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEEF1EC),
    );
    final points = <LatLng>[
      for (final line in objects.polylines) ...line.points,
      for (final m in objects.markers) m.position,
    ];
    if (points.isEmpty) return;
    var south = points.first.latitude, north = south;
    var west = points.first.longitude, east = west;
    for (final p in points) {
      south = math.min(south, p.latitude);
      north = math.max(north, p.latitude);
      west = math.min(west, p.longitude);
      east = math.max(east, p.longitude);
    }
    final midLat = (south + north) / 2 * math.pi / 180;
    final spanX = math.max((east - west) * math.cos(midLat), 1e-6);
    final spanY = math.max(north - south, 1e-6);
    const pad = 28.0;
    final scale = math.min(
      (size.width - 2 * pad) / spanX,
      (size.height - 2 * pad) / spanY,
    );
    final offX = (size.width - spanX * scale) / 2;
    final offY = (size.height - spanY * scale) / 2;
    Offset at(LatLng p) => Offset(
      offX + (p.longitude - west) * math.cos(midLat) * scale,
      offY + (north - p.latitude) * scale,
    );
    // A few faint roads so the ground reads as a map.
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 5;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y + 9 * i), Offset(size.width, y - 14), road);
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x - 20, 0), Offset(x + 12 * i, size.height), road);
    }
    final lines = objects.polylines.toList()
      ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    for (final line in lines) {
      if (line.points.length < 2) continue;
      final path = Path()
        ..moveTo(at(line.points.first).dx, at(line.points.first).dy);
      for (final p in line.points.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = line.color
          ..strokeWidth = line.width.toDouble()
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (final m in objects.markers) {
      final c = at(m.position);
      final pickup = m.markerId.value == 'pickup';
      canvas.drawCircle(c, 9, Paint()..color = Colors.white);
      if (pickup) {
        canvas.drawCircle(c, 6, Paint()..color = const Color(0xFF11181D));
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: 11, height: 11),
          Paint()..color = const Color(0xFF11181D),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RouteSketch old) => old.objects != objects;
}
