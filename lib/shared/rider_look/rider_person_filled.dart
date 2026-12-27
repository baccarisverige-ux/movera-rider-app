import 'package:flutter/widgets.dart';

/// The person of line_user.svg, filled (owner T13, APPROVED-ride-choice):
/// the head and the body in royal blue, no outline. Drawn on its 24 x 24
/// field; the line's width (1.7) is kept as a blue edge, so the filled
/// shape is as large as the line icon.
class RiderPersonFilled extends CustomPainter {
  const RiderPersonFilled({
    this.color = royalBlue,
    this.field = 24,
    this.footAt,
  });

  /// #4169E1.
  static const Color royalBlue = Color(0xFF4169E1);

  /// The shape's lowest ink on the 24 field: the body's end and half the
  /// line.
  static const double foot = 22 + 1.7 / 2;

  final Color color;

  /// The box is [field] units wide (the 24 field drawn larger or smaller
  /// in it; the person stays in the middle).
  final double field;

  /// Where the feet stand, as a share of the box's height; null: the
  /// person is in the box's middle.
  final double? footAt;

  static final Path _body = Path()
    ..moveTo(20, 17.5)
    ..cubicTo(20, 19.9853, 20, 22, 12, 22)
    ..cubicTo(4, 22, 4, 19.9853, 4, 17.5)
    ..cubicTo(4, 15.0147, 7.58172, 13, 12, 13)
    ..cubicTo(16.4183, 13, 20, 15.0147, 20, 17.5)
    ..close();

  /// Paints the person on a 24 x 24 field; the canvas is already scaled.
  static void paintOn(Canvas canvas, Color color) {
    final fill = Paint()..color = color;
    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final paint in [fill, edge]) {
      canvas
        ..drawCircle(const Offset(12, 6), 4, paint)
        ..drawPath(_body, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / field;
    final footAt = this.footAt;
    canvas
      ..save()
      ..translate(
        size.width / 2 - 12 * unit,
        footAt == null
            ? size.height / 2 - 12 * unit
            : size.height * footAt - foot * unit,
      )
      ..scale(unit);
    paintOn(canvas, color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RiderPersonFilled old) =>
      old.color != color || old.field != field || old.footAt != footAt;
}
