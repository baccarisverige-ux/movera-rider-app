import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/painting.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';

/// Owner 2026-12-12 (mockup plan/mockups/dot-animation/
/// movera_dot_mockup_v3.mp4): the rider's "my position" dot on Home's map,
/// driven by the map's zoom, continuously and in both directions.
///
/// - Zoomed far out ([farZoom]): the blue dot in a white ring, inside a
///   clean blue accuracy circle (19 % blue fill, a soft edge, no line).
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
  /// Owner 2026-12-12 (TestFlight 113): the arc is full at the "my
  /// position" zoom (13.8, recenterZoom), so the band sits lower than the
  /// first 13 → 17.
  static const double farZoom = 10.5;
  static const double nearZoom = 14.5;

  /// The zoom range is drawn in this many steps (about 0.17 zoom levels a
  /// step: the size changes look continuous during a pinch).
  static const int steps = 24;

  /// Mockup v3 numbers (supervisor 2026-12-12, pt on a 402 pt screen).
  /// The dot and its white ring. Owner 2026-12-27 (APPROVED-home-3-sheet-
  /// down, "Ok"): the owner's blue (59,108,232), before #3484F6.
  static const Color blue = Color(0xFF3B6CE8);
  static const double dotRadius = 6;
  static const double ringFar = 1.7;
  static const double ringNear = 4.7;

  /// The dot's drop shadow: black 24 %, blur 1.7, 1 pt down.
  static const Color shadow = Color(0x3D000000);
  static const double shadowBlur = 1.7;
  static const double shadowDy = 1;

  /// The accuracy circle: its radius far out (the old halo's size) and its
  /// fill (19 %). Near, it ends inside the dot at [circleNearFactor] × the
  /// dot's radius. Owner 2026-12-27 (APPROVED-home-3-sheet-down): no line
  /// round it ([circleEdgeWidth] 0, before 1 pt at 67 %), a soft edge
  /// ([circleSoftEdge], the blur of its rim in pt).
  static const double circleFar = 60;
  static const double circleNearFactor = 0.6;
  static const Color circleFill = Color(0x303B6CE8);
  static const Color circleEdge = Color(0x003B6CE8);
  static const double circleEdgeWidth = 0;
  static const double circleSoftEdge = 0.9;

  /// The orientation arc: just outside the ring, its stroke, its full span
  /// and the soft glow under it.
  static const double arcGap = 2.3;
  static const double arcStroke = 2.3;
  static const double arcSweepDegrees = 85;
  static const double arcGlowStroke = 3.3;
  static const double arcGlowBlur = 1.3;
  static const Color arcGlow = Color(0x593B6CE8);

  /// The beam: a fan from the ring outwards, [beamLength] past the ring,
  /// [beamExtraDegrees] wider than the arc on each side, 67 % at the dot.
  static const double beamLength = 40;
  static const double beamExtraDegrees = 8;
  static const double beamAlpha = 0.67;
  static const double beamBlur = 1.7;

  /// Room for the soft shadow, the glow and the beam's soft edge.
  static const double margin = 5.3;

  /// The web turns the beam in the bitmap, in steps of this many degrees.
  static const int webHeadingStep = 10;

  static double _smooth(double x) {
    final v = x.clamp(0.0, 1.0);
    return v * v * (3 - 2 * v);
  }

  /// The mockup's u: how far [zoom] is from far (0) to near (1), eased
  /// (smoothstep). With [reduceMotion] the dot shows only the far and the
  /// near look (no in-between steps).
  static double phaseFor(double zoom, {bool reduceMotion = false}) {
    if (!zoom.isFinite) return 0;
    final x = ((zoom - farZoom) / (nearZoom - farZoom)).clamp(0.0, 1.0);
    if (reduceMotion) return x < 0.5 ? 0 : 1;
    return _smooth(x);
  }

  /// The drawn step of [phase].
  static int stepFor(double phase) => (phase.clamp(0.0, 1.0) * steps).round();

  /// The phase a [step] is drawn at.
  static double phaseOf(int step) => step.clamp(0, steps) / steps;

  // The look at u (0 far .. 1 near).

  /// The accuracy circle's radius on screen: from [circleFar] to inside
  /// the dot.
  static double circleRadius(double u) => ui.lerpDouble(
    circleFar,
    circleNearFactor * dotRadius,
    u.clamp(0.0, 1.0),
  )!;

  /// The circle fades out between u 0.85 and 0.99.
  static double circleOpacity(double u) =>
      1 - ((u - 0.85) / 0.14).clamp(0.0, 1.0);

  /// The white ring's width.
  static double ringWidth(double u) =>
      ui.lerpDouble(ringFar, ringNear, u.clamp(0.0, 1.0))!;

  /// k: the arc and the beam come in between u 0.45 and 0.75, before the
  /// circle reaches the dot.
  static double beamOpacity(double u) => _smooth((u - 0.45) / 0.3);

  /// The pin's bitmap is the same size at every step (so its anchor never
  /// moves): room for the thickest ring and the shadow.
  static double get pinSide => 2 * (dotRadius + ringNear + margin);

  static double get beamSide =>
      2 * (dotRadius + ringNear + ringNear + beamLength + margin);

  /// Paints the accuracy circle at [u], centred on [centre].
  static void paintCircle(Canvas canvas, double u, Offset centre) {
    final opacity = circleOpacity(u);
    if (opacity <= 0) return;
    final r = circleRadius(u);
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..color = circleFill.withValues(alpha: circleFill.a * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, circleSoftEdge)
        ..isAntiAlias = true,
    );
    if (circleEdgeWidth > 0) {
      canvas.drawCircle(
        centre,
        math.max(0, r - circleEdgeWidth / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = circleEdgeWidth
          ..color = circleEdge.withValues(alpha: circleEdge.a * opacity)
          ..isAntiAlias = true,
      );
    }
  }

  /// Paints the blue dot in its white ring at [u], with its drop shadow.
  static void paintPin(Canvas canvas, double u, Offset centre) {
    final outer = dotRadius + ringWidth(u);
    canvas
      ..drawCircle(
        centre.translate(0, shadowDy),
        outer,
        Paint()
          ..color = shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, shadowBlur),
      )
      ..drawCircle(centre, outer, Paint()..color = const Color(0xFFFFFFFF))
      ..drawCircle(centre, dotRadius, Paint()..color = blue);
  }

  /// Paints the beam and the orientation arc at [u], pointing
  /// [headingDegrees] (0 = up on the bitmap).
  static void paintBeam(
    Canvas canvas,
    double u,
    Offset centre, {
    double headingDegrees = 0,
  }) {
    final k = beamOpacity(u);
    if (k <= 0) return;
    final ring = ringWidth(u);
    final up = (headingDegrees - 90) * math.pi / 180;
    final inner = dotRadius + ring;
    final span = arcSweepDegrees * k;
    // The beam: a fan from the ring outwards, 67 % near the dot fading to
    // nothing at its end, with soft edges.
    final reach = inner + (ring + beamLength) * k;
    final half = (span / 2 + beamExtraDegrees) * math.pi / 180;
    final fan = Path()
      ..moveTo(centre.dx, centre.dy)
      ..arcTo(
        Rect.fromCircle(center: centre, radius: reach),
        up - half,
        2 * half,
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
            reach,
            [blue.withValues(alpha: beamAlpha * k), blue.withValues(alpha: 0)],
            [inner / reach, 1],
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, beamBlur),
      )
      ..restore();
    // The arc just outside the white ring, on a soft glow.
    final sweep = span * math.pi / 180;
    final arcRect = Rect.fromCircle(center: centre, radius: inner + arcGap);
    canvas
      ..drawArc(
        arcRect,
        up - sweep / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = arcGlowStroke
          ..strokeCap = StrokeCap.round
          ..color = arcGlow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, arcGlowBlur),
      )
      ..drawArc(
        arcRect,
        up - sweep / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = arcStroke
          ..strokeCap = StrokeCap.round
          ..color = blue,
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
      // Room round the circle for its soft edge (the anchor stays the
      // middle, so the circle stays on the rider).
      final side = 2 * (circleRadius(t) + 3 * circleSoftEdge);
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
