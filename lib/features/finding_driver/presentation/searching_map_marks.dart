import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart'
    show markerPixelRatio;

/// Owner-approved colours of the searching screen (2026-11-23).
abstract final class SearchingMarkColors {
  /// The rider's pin when the rider shares the location (Movera blue).
  static const Color known = Color(0xFF2F4FE0);

  /// The rider's pin when the location is not shared (no permission / no
  /// fix).
  static const Color unknown = Color(0xFFC3C7CE);

  /// The wave around the grey pin: a darker grey, so it is seen on the map.
  static const Color unknownWave = Color(0xFF8C939E);

  /// The locked pin.
  static const Color badge = AppColor.navy;

  /// The black pill buttons of the share sheet and the pickup edit card.
  static const Color pill = Color(0xFF111614);
}

/// Job 16 (owner 2026-12-22, pictures job-16-pin-wave): the rider's own pin
/// on the searching map, round and flat, 38 pt with its white ring: a white
/// person on blue while the rider shares the location, on grey while not.
/// The ring blinks very lightly and a small, very light wave in the same
/// colour goes out to 56 pt. Two markers: the wave under the pin.
abstract final class SearchingRiderMarker {
  /// The pin with its ring, and the disc inside.
  static const double pin = 38;
  static const double _disc = 34.4;

  /// The widest the wave gets.
  static const double waveMax = 56;

  /// The side of both bitmaps in logical points.
  static const double side = 64;

  /// Anchored at the pin's centre.
  static const Offset anchor = Offset(0.5, 0.5);

  /// One step of the movement. The ring blinks in 1.8 s; a wave lasts 2.4 s
  /// and a new one starts every 1.2 s, so 12 pictures are the whole wave.
  static const Duration tick = Duration(milliseconds: 100);
  static const int ringSteps = 18;
  static const int waveSteps = 12;

  /// How strong the ring is at [step]: from 1 down to 0.72 and back.
  static double ringAt(int step) =>
      0.86 + 0.14 * math.cos(2 * math.pi * (step % ringSteps) / ringSteps);

  static final Map<(bool, int), BitmapDescriptor> _pins = {};
  static final Map<(bool, int), BitmapDescriptor> _waves = {};

  /// The pictures of the blue ([known]) or grey pin, by ring step. The way
  /// back up is the way down again, so only half of them are drawn.
  static Future<List<BitmapDescriptor>> pins({
    required bool known,
    int steps = ringSteps,
  }) async => [
    for (var i = 0; i < steps; i++)
      await _once(_pins, (
        known,
        i <= ringSteps ~/ 2 ? i : ringSteps - i,
      ), (canvas, step) => paintPin(canvas, known: known, ring: ringAt(step))),
  ];

  /// The pictures of the wave, by step.
  static Future<List<BitmapDescriptor>> waves({required bool known}) async => [
    for (var i = 0; i < waveSteps; i++)
      await _once(
        _waves,
        (known, i),
        (canvas, step) =>
            paintWave(canvas, known: known, at: step / waveSteps / 2),
      ),
  ];

  static Future<BitmapDescriptor> _once(
    Map<(bool, int), BitmapDescriptor> cache,
    (bool, int) key,
    void Function(Canvas canvas, int step) draw,
  ) async => cache[key] ??= await _bitmap(
    const Size.square(side),
    (canvas) => draw(canvas, key.$2),
  );

  static const Offset _centre = Offset(side / 2, side / 2);

  static void paintPin(Canvas canvas, {required bool known, double ring = 1}) {
    canvas
      ..drawCircle(
        _centre.translate(0, 1),
        20,
        Paint()
          ..color = const Color(0x461E283C)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.7),
      )
      ..drawCircle(
        _centre,
        pin / 2,
        Paint()..color = Colors.white.withValues(alpha: ring),
      )
      ..drawCircle(
        _centre,
        _disc / 2,
        Paint()
          ..color = known
              ? SearchingMarkColors.known
              : SearchingMarkColors.unknown,
      );
    final white = Paint()..color = Colors.white;
    canvas
      ..drawCircle(_centre.translate(0, -4), 3.7, white)
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            _centre.dx - 6.8,
            _centre.dy + 1,
            _centre.dx + 6.8,
            _centre.dy + 7.5,
          ),
          topLeft: const Radius.circular(6.5),
          topRight: const Radius.circular(6.5),
        ),
        white,
      );
  }

  /// The wave at [at] (0..1): two rings, half a wave apart, each getting
  /// wider and fainter.
  static void paintWave(Canvas canvas, {required bool known, double at = 0}) {
    final color = known
        ? SearchingMarkColors.known
        : SearchingMarkColors.unknownWave;
    for (final t in [at % 1, (at + 0.5) % 1]) {
      final left = 1 - t;
      canvas.drawCircle(
        _centre,
        18 + (waveMax / 2 - 18) * (1 - math.pow(left, 1.6)),
        Paint()..color = color.withValues(alpha: 0.37 * math.pow(left, 1.3)),
      );
    }
  }
}

/// Job 16 (owner 2026-12-22, picture job-16-adjust-location number 1): the
/// white "Adjust location" pill beside the locked pickup pin, with a blue
/// location sign. The bitmap starts [gap] points right of the pin, so it is
/// anchored at its left edge, half height.
abstract final class AdjustPillMarker {
  static const double gap = 24;
  static const double height = 28;

  /// Free room above and below, for the shadow and the finger.
  static const double _room = 4;

  /// The pill's left edge to the text, and the text to its right edge.
  static const double _textAt = 24;
  static const double _end = 10;

  static final Map<String, BitmapDescriptor> _cache = {};

  static const Offset anchor = Offset(0, 0.5);

  static Future<BitmapDescriptor> createIcon(String label) {
    final done = _cache[label];
    if (done != null) return Future.value(done);
    return _bitmap(
      sizeFor(label),
      (canvas) => paint(canvas, label),
    ).then((icon) => _cache[label] = icon);
  }

  static TextPainter _label(String label) => TextPainter(
    text: TextSpan(
      text: label,
      style: moveraFont(
        color: const Color(0xFF111111),
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  /// The bitmap's size for [label], in logical points.
  static Size sizeFor(String label) => Size(
    gap + _textAt + _label(label).width + _end + _room,
    height + 2 * _room,
  );

  /// Paints the pill for [label] (origin top left of [sizeFor]).
  static void paint(Canvas canvas, String label) {
    final text = _label(label);
    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(gap, _room, _textAt + text.width + _end, height),
      const Radius.circular(height / 2),
    );
    canvas
      ..drawRRect(
        pill.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x32141E2D)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.7),
      )
      ..drawRRect(pill, Paint()..color = Colors.white);
    _sign(canvas, const Offset(gap + 14, _room + height / 2), 14);
    text.paint(
      canvas,
      Offset(gap + _textAt, _room + (height - text.height) / 2),
    );
  }

  /// The blue location sign, drawn on a 24 x 24 grid.
  static void _sign(Canvas canvas, Offset centre, double size) {
    final blue = Paint()..color = SearchingMarkColors.known;
    canvas
      ..save()
      ..translate(centre.dx - size / 2, centre.dy - size / 2)
      ..scale(size / 24)
      ..drawCircle(const Offset(12, 9), 7.5, blue)
      ..drawPath(
        Path()
          ..moveTo(5.6, 13)
          ..lineTo(18.4, 13)
          ..lineTo(12, 22.5)
          ..close(),
        blue,
      )
      ..drawCircle(const Offset(12, 9), 2.8, Paint()..color = Colors.white)
      ..restore();
  }
}

Future<BitmapDescriptor> _bitmap(Size size, void Function(Canvas) draw) async {
  const ratio = markerPixelRatio;
  final width = (size.width * ratio).ceil();
  final height = (size.height * ratio).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(ratio, ratio);
  draw(canvas);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (data == null) {
    return BitmapDescriptor.bytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
  }
  return BitmapDescriptor.bytes(
    data.buffer.asUint8List(),
    width: width / ratio,
    height: height / ratio,
    imagePixelRatio: ratio,
  );
}
