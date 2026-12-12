import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/painting.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

/// Owner 2026-12-12 (mockup plan/mockups/dot-animation/
/// movera_dot_mockup_v3.mp4): the rider's "my position" dot on Home's map,
/// driven by the map's zoom, continuously and in both directions.
///
/// - Zoomed far out ([farZoom]): the blue dot in a white ring, inside a
///   clean blue accuracy circle (about 20 % blue fill, a thin blue edge).
///   It replaces the grey halo ([RiderAccuracyHalo]).
/// - Zooming in: the circle shrinks smoothly towards the dot and the white
///   ring grows thicker (the dot stays blue).
/// - Before the circle reaches the dot, a blue orientation arc (about 85°)
///   shows on the white ring, with a soft blue beam fanning out from it,
///   pointing the phone's heading (the compass). No heading: no arc, no
///   beam.
/// - Then the circle goes inside the dot and is gone; the arc and the beam
///   stay ([nearZoom]).
/// - Zooming out runs the same steps backwards.
///
/// Each part is a screen-fixed map marker drawn once per [steps] step of
/// the zoom ([phaseFor]) and kept, so a pinch never re-draws a bitmap per
/// frame: the circle and the dot with its ring change by step, the arc and
/// beam turn with the heading through the marker's rotation (on the web,
/// where the map ignores marker rotation, the turn is drawn into the
/// bitmap in [webHeadingStep] steps).
abstract final class RiderPositionDot {
  /// The new dot; false brings back the flat pin and the grey halo
  /// (Rule 21).
  static bool enabled = true;

  /// The zoom where the dot is fully "far" (circle at its largest) and
  /// fully "near" (circle gone, arc and beam shown).
  static const double farZoom = 13;
  static const double nearZoom = 17;

  /// The zoom range is drawn in this many steps (about 0.17 zoom levels a
  /// step: the size changes look continuous during a pinch).
  static const int steps = 24;

  /// The dot ([MoveraRiderPuckMarker.blue]) and its white ring.
  static const Color blue = MoveraRiderPuckMarker.blue;
  static const double dotRadius = MoveraRiderPuckMarker.dotDiameter / 2;
  static const double ringFar = MoveraRiderPuckMarker.ringWidth;
  static const double ringNear = 4.25;

  /// The accuracy circle: its radius far out, its fill and edge.
  static const double circleFar = 60;
  static const Color circleFill = Color(0x33008CFA);
  static const Color circleEdge = Color(0x99008CFA);
  static const double circleEdgeWidth = 1;

  /// The orientation arc on the ring and the beam fanning out from it.
  static const double arcSweepDegrees = 85;
  static const double beamSweepDegrees = 64;
  static const double beamLength = 46;

  /// Room for the soft shadow and the beam's soft edge.
  static const double margin = 4.25;

  /// The web turns the beam in the bitmap, in steps of this many degrees.
  static const int webHeadingStep = 10;

  /// How far [zoom] is from far (0) to near (1). With [reduceMotion] the
  /// dot shows only the far and the near look (no in-between steps).
  static double phaseFor(double zoom, {bool reduceMotion = false}) {
    if (!zoom.isFinite) return 0;
    final t = ((zoom - farZoom) / (nearZoom - farZoom)).clamp(0.0, 1.0);
    if (reduceMotion) return t < 0.5 ? 0 : 1;
    return t;
  }

  /// The drawn step of [phase].
  static int stepFor(double phase) => (phase.clamp(0.0, 1.0) * steps).round();

  /// The phase a [step] is drawn at.
  static double phaseOf(int step) => step.clamp(0, steps) / steps;

  // The look at phase t (0 far .. 1 near).

  /// The accuracy circle's radius on screen: from [circleFar] down to the
  /// dot by phase 0.85.
  static double circleRadius(double t) {
    final k = Curves.easeInOut.transform((t / 0.85).clamp(0.0, 1.0));
    return ui.lerpDouble(circleFar, dotRadius, k)!;
  }

  /// The circle fades as it goes inside the dot (phase 0.72 to 0.88).
  static double circleOpacity(double t) =>
      1 - Curves.easeIn.transform(((t - 0.72) / 0.16).clamp(0.0, 1.0));

  /// The white ring's width.
  static double ringWidth(double t) =>
      ui.lerpDouble(ringFar, ringNear, Curves.easeInOut.transform(t))!;

  /// The arc and the beam come in before the circle reaches the dot
  /// (phase 0.45 to 0.65; the circle is still about twice the ring then).
  static double beamOpacity(double t) =>
      Curves.easeOut.transform(((t - 0.45) / 0.2).clamp(0.0, 1.0));

  /// The pin's bitmap is the same size at every step (so its anchor never
  /// moves): room for the thickest ring and the shadow.
  static double get pinSide => 2 * (dotRadius + ringNear + margin);

  static double get beamSide =>
      2 * (dotRadius + ringNear + beamLength + margin);

  /// Paints the accuracy circle at [t], centred on [centre].
  static void paintCircle(Canvas canvas, double t, Offset centre) {
    final opacity = circleOpacity(t);
    if (opacity <= 0) return;
    final r = circleRadius(t);
    canvas
      ..drawCircle(
        centre,
        r,
        Paint()
          ..color = circleFill.withValues(alpha: circleFill.a * opacity)
          ..isAntiAlias = true,
      )
      ..drawCircle(
        centre,
        r - circleEdgeWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = circleEdgeWidth
          ..color = circleEdge.withValues(alpha: circleEdge.a * opacity)
          ..isAntiAlias = true,
      );
  }

  /// Paints the blue dot in its white ring at [t], with a very soft
  /// shadow.
  static void paintPin(Canvas canvas, double t, Offset centre) {
    final ring = ringWidth(t);
    final outer = dotRadius + ring;
    canvas
      ..drawCircle(
        centre.translate(0, 0.6),
        outer + 0.4,
        Paint()
          ..color = MoveraRiderPuckMarker.shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.3),
      )
      ..drawCircle(centre, outer, Paint()..color = const Color(0xFFFFFFFF))
      ..drawCircle(centre, dotRadius, Paint()..color = blue);
  }

  /// Paints the orientation arc on the ring and the soft beam at [t],
  /// pointing [headingDegrees] (0 = up on the bitmap).
  static void paintBeam(
    Canvas canvas,
    double t,
    Offset centre, {
    double headingDegrees = 0,
  }) {
    final opacity = beamOpacity(t);
    if (opacity <= 0) return;
    final ring = ringWidth(t);
    final up = (headingDegrees - 90) * math.pi / 180;
    final inner = dotRadius + ring;
    // The beam: a fan from the ring outwards, light near the dot and
    // fading to nothing, with soft sides.
    final beamSweep = beamSweepDegrees * math.pi / 180;
    final fan = Path()
      ..moveTo(centre.dx, centre.dy)
      ..arcTo(
        Rect.fromCircle(center: centre, radius: inner + beamLength),
        up - beamSweep / 2,
        beamSweep,
        false,
      )
      ..close();
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Rect.fromCircle(center: centre, radius: beamSide))
          ..addOval(Rect.fromCircle(center: centre, radius: inner)),
      )
      ..drawPath(
        fan,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            inner + beamLength,
            [
              blue.withValues(alpha: 0.34 * opacity),
              blue.withValues(alpha: 0.16 * opacity),
              blue.withValues(alpha: 0),
            ],
            [inner / (inner + beamLength), 0.55, 1],
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
      )
      ..restore();
    // The arc on the white ring.
    final arcSweep = arcSweepDegrees * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: dotRadius + ring / 2),
      up - arcSweep / 2,
      arcSweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring * 0.82
        ..strokeCap = StrokeCap.round
        ..color = blue.withValues(alpha: opacity),
    );
  }

  static final Map<String, Future<BitmapDescriptor?>> _cache = {};

  static final Map<String, RiderDotIcons> _ready = {};
  static final Set<String> _loading = {};

  /// The three bitmaps of [step] when they are drawn, else null: then they
  /// are drawn in the background and [onReady] runs once they are (the
  /// caller paints again). [headingDegrees] null: no compass, no beam.
  static RiderDotIcons? iconsFor(
    int step,
    double pixelRatio, {
    double? headingDegrees,
    void Function()? onReady,
  }) {
    final heading = headingDegrees == null
        ? null
        : (kIsWeb ? webHeadingFor(headingDegrees) : 0);
    final key = '$step@$pixelRatio/$heading';
    final ready = _ready[key];
    if (ready != null) return ready;
    if (_loading.add(key)) {
      Future.wait([
        circleIcon(step, pixelRatio),
        pinIcon(step, pixelRatio),
        if (heading != null)
          beamIcon(step, pixelRatio, headingDegrees: heading.toDouble()),
      ]).then((icons) {
        _loading.remove(key);
        _ready[key] = (
          circle: icons[0],
          pin: icons[1]!,
          beam: icons.length > 2 ? icons[2] : null,
        );
        onReady?.call();
      });
    }
    return null;
  }

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _ready.clear();
    _loading.clear();
  }

  /// The accuracy circle bitmap of [step] at [pixelRatio]; null when the
  /// circle is gone at that step.
  static Future<BitmapDescriptor?> circleIcon(int step, double pixelRatio) {
    final t = phaseOf(step);
    if (circleOpacity(t) <= 0) return Future.value();
    return _cache.putIfAbsent('c$step@$pixelRatio', () {
      // The edge is stroked inside the radius.
      final side = 2 * circleRadius(t);
      return _bitmap(side, pixelRatio, (canvas) {
        paintCircle(canvas, t, Offset(side / 2, side / 2));
      });
    });
  }

  /// The dot-and-ring bitmap of [step] at [pixelRatio].
  static Future<BitmapDescriptor?> pinIcon(int step, double pixelRatio) {
    final t = phaseOf(step);
    return _cache.putIfAbsent('p$step@$pixelRatio', () {
      final side = pinSide;
      return _bitmap(side, pixelRatio, (canvas) {
        paintPin(canvas, t, Offset(side / 2, side / 2));
      });
    });
  }

  /// The arc-and-beam bitmap of [step] at [pixelRatio], pointing up (the
  /// map turns it to the heading); null before the arc shows. On the web
  /// [headingDegrees] is drawn in ([webHeadingStep] steps).
  static Future<BitmapDescriptor?> beamIcon(
    int step,
    double pixelRatio, {
    double headingDegrees = 0,
  }) {
    final t = phaseOf(step);
    if (beamOpacity(t) <= 0) return Future.value();
    final heading = kIsWeb ? webHeadingFor(headingDegrees) : 0;
    return _cache.putIfAbsent('b$step@$pixelRatio/$heading', () {
      final side = beamSide;
      return _bitmap(side, pixelRatio, (canvas) {
        paintBeam(
          canvas,
          t,
          Offset(side / 2, side / 2),
          headingDegrees: heading.toDouble(),
        );
      });
    });
  }

  /// [headingDegrees] snapped to [webHeadingStep].
  static int webHeadingFor(double headingDegrees) {
    if (!headingDegrees.isFinite) return 0;
    return ((headingDegrees % 360) / webHeadingStep).round() *
        webHeadingStep %
        360;
  }

  static Future<BitmapDescriptor?> _bitmap(
    double side,
    double pixelRatio,
    void Function(Canvas canvas) draw,
  ) async {
    final ratio = pixelRatio.isFinite && pixelRatio > 0 ? pixelRatio : 1.0;
    final px = (side * ratio).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio, ratio);
    draw(canvas);
    final image = await recorder.endRecording().toImage(px, px);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) {
      // An invisible marker rather than Google's default red pin.
      return BitmapDescriptor.bytes(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );
    }
    return BitmapDescriptor.bytes(
      data.buffer.asUint8List(),
      width: px / ratio,
      height: px / ratio,
      imagePixelRatio: ratio,
    );
  }
}

/// The drawn parts of one step: the accuracy circle (null once it is
/// inside the dot), the dot in its ring, and the arc with the beam (null
/// before it shows, or without a compass heading).
typedef RiderDotIcons = ({
  BitmapDescriptor? circle,
  BitmapDescriptor pin,
  BitmapDescriptor? beam,
});
