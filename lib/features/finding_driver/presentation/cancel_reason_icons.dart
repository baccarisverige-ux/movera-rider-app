import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The icons of the cancel sheet's reasons, drawn after the owner's own
/// picture (decision 301, owner-cancel-ride-2026-12-23.png): a thin dark line
/// with the detail in blue. One unit is one point; the drawing is [size] x
/// [size].
class CancelReasonIcon extends StatelessWidget {
  const CancelReasonIcon(this.code, {super.key, this.detail = true});

  /// The contract's reason code; an unknown one gets the speech bubble.
  final String code;

  /// False: without the blue cross (the box that offers the change).
  final bool detail;

  static const double size = 27;
  static const double line = 1.35;
  static const ink = Color(0xFF0D111A);
  static const blue = Color(0xFF2F4FE0);

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(size),
    painter: _ReasonPainter(code, detail),
  );
}

/// The check of the chosen reason.
class CancelReasonCheck extends StatelessWidget {
  const CancelReasonCheck({super.key});

  static const width = 9.8;

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(width, 8.2), painter: _CheckPainter());
}

/// The flash of the upgrade offer.
class CancelBolt extends StatelessWidget {
  const CancelBolt({super.key});

  @override
  Widget build(BuildContext context) => const CustomPaint(
    size: Size.square(CancelReasonIcon.size),
    painter: _BoltPainter(),
  );
}

Paint _line(Color color, [double width = CancelReasonIcon.line]) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0.9, 4.5)
      ..lineTo(3.6, 7.3)
      ..lineTo(8.9, 0.9),
    _line(CancelReasonIcon.ink, 1.65),
  );

  @override
  bool shouldRepaint(_CheckPainter old) => false;
}

class _BoltPainter extends CustomPainter {
  const _BoltPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(15, 4)
      ..lineTo(6.5, 15)
      ..lineTo(12, 15)
      ..lineTo(11, 23)
      ..lineTo(20.5, 11.5)
      ..lineTo(14.5, 11.5)
      ..close(),
    Paint()..color = CancelReasonIcon.blue,
  );

  @override
  bool shouldRepaint(_BoltPainter old) => false;
}

class _ReasonPainter extends CustomPainter {
  const _ReasonPainter(this.code, this.detail);

  final String code;
  final bool detail;

  static final _dark = _line(CancelReasonIcon.ink);
  static final _blue = _line(CancelReasonIcon.blue, 1.5);
  static final _dot = Paint()..color = CancelReasonIcon.blue;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / CancelReasonIcon.size);
    switch (code) {
      case 'pickup_incorrect':
        _pin(canvas);
      case 'wait_too_long':
        _watch(canvas);
      case 'wrong_ride_option':
        _car(canvas);
      case 'requested_by_mistake':
        _finger(canvas);
      case 'destination_change':
        _flag(canvas);
      case 'plans_changed':
        _calendar(canvas);
      case 'driver_not_suitable':
        _driver(canvas);
      default:
        _bubble(canvas);
    }
  }

  void _cross(Canvas canvas) {
    if (!detail) return;
    canvas
      ..drawLine(const Offset(17.3, 17.7), const Offset(22, 22.4), _blue)
      ..drawLine(const Offset(22, 17.7), const Offset(17.3, 22.4), _blue);
  }

  void _pin(Canvas canvas) {
    final path = Path();
    if (detail) {
      // Open at the right side: the cross stands there.
      path
        ..moveTo(19.2, 14.7)
        ..cubicTo(19.95, 13.4, 20.4, 12.2, 20.4, 10.8)
        ..arcToPoint(
          const Offset(5.2, 10.8),
          radius: const Radius.circular(7.6),
          clockwise: false,
        )
        ..cubicTo(5.2, 15.1, 9.3, 19.7, 12.7, 23.1)
        ..lineTo(14.2, 21.6);
    } else {
      path
        ..moveTo(12.8, 23.1)
        ..cubicTo(16.3, 19.7, 20.4, 15.1, 20.4, 10.8)
        ..arcToPoint(
          const Offset(5.2, 10.8),
          radius: const Radius.circular(7.6),
          clockwise: false,
        )
        ..cubicTo(5.2, 15.1, 9.3, 19.7, 12.8, 23.1)
        ..close();
    }
    canvas
      ..drawPath(path, _dark)
      ..drawCircle(const Offset(12.75, 10.9), 2.85, _dark);
    _cross(canvas);
  }

  void _watch(Canvas canvas) {
    canvas
      ..drawCircle(const Offset(13.4, 14.6), 8.5, _dark)
      ..drawLine(const Offset(13.4, 3.4), const Offset(13.4, 6), _dark)
      ..drawLine(const Offset(11, 3.3), const Offset(15.9, 3.3), _dark)
      ..drawLine(
        const Offset(20.4, 6.6),
        const Offset(21.4, 7.4),
        _line(CancelReasonIcon.ink, 1.7),
      )
      ..drawLine(const Offset(13.4, 9.2), const Offset(13.4, 14.8), _blue)
      ..drawCircle(const Offset(13.4, 14.8), 0.95, _dot);
  }

  void _car(Canvas canvas) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(3.8, 17.3)
          ..cubicTo(2.4, 17.2, 1.7, 16.5, 1.7, 15.2)
          ..lineTo(1.7, 12.7)
          ..cubicTo(1.7, 11.4, 2.2, 10.8, 3.4, 10.7)
          ..cubicTo(5.8, 10.5, 6.4, 7.8, 9.4, 7.8)
          ..lineTo(14, 7.8)
          ..cubicTo(16.6, 7.8, 17.5, 10.4, 20, 11.1)
          ..cubicTo(22.1, 11.7, 25.2, 11.6, 25.2, 14.4)
          ..lineTo(25.2, 15.7)
          ..cubicTo(25.2, 16.8, 24.7, 17.3, 23.6, 17.3)
          ..lineTo(23.2, 17.3),
        _dark,
      )
      ..drawLine(const Offset(9.2, 17.4), const Offset(17.9, 17.4), _dark)
      ..drawLine(const Offset(6.9, 11.45), const Offset(19.8, 11.45), _dark)
      ..drawLine(const Offset(11.2, 7.9), const Offset(11.2, 11.4), _dark)
      ..drawCircle(const Offset(6.45, 16.9), 2.3, _dark)
      ..drawCircle(const Offset(20.6, 16.9), 2.3, _dark);
  }

  void _finger(Canvas canvas) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(10, 16.9)
          ..lineTo(10, 7.5)
          ..arcToPoint(
            const Offset(13.1, 7.5),
            radius: const Radius.circular(1.55),
          )
          ..lineTo(13.1, 12.1)
          ..cubicTo(14, 11.6, 15.3, 11.7, 16, 12.2)
          ..cubicTo(16.8, 12.1, 17.8, 12.3, 18.4, 12.8)
          ..cubicTo(20, 12.9, 20.8, 13.8, 20.8, 15.2)
          ..lineTo(20.8, 18.1)
          ..cubicTo(20.8, 21.8, 18.4, 24, 14.8, 24)
          ..cubicTo(11.8, 24, 10, 22.4, 8.6, 20.3)
          ..lineTo(5.8, 17)
          ..cubicTo(4.3, 15.1, 6, 13.5, 7.8, 14.7)
          ..close(),
        _dark,
      )
      ..drawArc(
        Rect.fromCircle(center: const Offset(11.5, 7), radius: 4.35),
        _rad(145),
        _rad(238),
        false,
        _blue,
      );
  }

  void _flag(Canvas canvas) {
    const xs = [5.6, 9.9, 13.5, 17.1, 21.4];
    const rows = [
      [5.0, 4.3, 4.9, 6.1, 5.6],
      [8.8, 8.3, 9.0, 9.9, 9.8],
      [12.3, 11.9, 12.5, 13.5, 13.4],
      [16.2, 15.4, 16.1, 17.3, 16.9],
    ];
    final fill = Paint()..color = CancelReasonIcon.ink;
    for (var r = 0; r < 3; r++) {
      for (var c = r.isEven ? 0 : 1; c < 4; c += 2) {
        canvas.drawPath(
          Path()
            ..moveTo(xs[c], rows[r][c])
            ..lineTo(xs[c + 1], rows[r][c + 1])
            ..lineTo(xs[c + 1], rows[r + 1][c + 1])
            ..lineTo(xs[c], rows[r + 1][c])
            ..close(),
          fill,
        );
      }
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(5.6, 5)
          ..cubicTo(7.4, 4.1, 9.4, 4, 11, 4.4)
          ..cubicTo(14, 5.1, 16.3, 6.3, 18.6, 6.3)
          ..cubicTo(19.8, 6.3, 20.7, 6, 21.4, 5.5)
          ..lineTo(21.4, 16)
          ..cubicTo(21, 17, 20, 17.4, 18.4, 17.4)
          ..cubicTo(15.4, 17.4, 12.6, 15.4, 9.4, 15.4)
          ..cubicTo(7.8, 15.4, 6.6, 15.8, 5.6, 16.3),
        _line(CancelReasonIcon.ink, 1.2),
      )
      ..drawLine(const Offset(5.6, 3.8), const Offset(5.6, 23.3), _dark);
  }

  void _calendar(Canvas canvas) {
    canvas
      ..drawRRect(
        RRect.fromLTRBR(4.2, 5.5, 22.6, 22.9, const Radius.circular(2.5)),
        _dark,
      )
      ..drawLine(const Offset(4.2, 10), const Offset(22.6, 10), _dark)
      ..drawLine(const Offset(8.4, 3.7), const Offset(8.4, 6.9), _dark)
      ..drawLine(const Offset(18.4, 3.7), const Offset(18.4, 6.9), _dark);
    for (final dot in const [
      Offset(11.7, 13.2),
      Offset(15.2, 13.2),
      Offset(18.6, 13.2),
      Offset(8.35, 16.25),
      Offset(11.7, 16.25),
      Offset(15.2, 16.25),
      Offset(18.6, 16.25),
      Offset(8.35, 19.4),
      Offset(11.7, 19.4),
      Offset(15.2, 19.4),
    ]) {
      canvas.drawCircle(dot, 0.8, _dot);
    }
  }

  void _bubble(Canvas canvas) {
    final oval = Rect.fromCenter(
      center: const Offset(13.4, 12.65),
      width: 19.8,
      height: 16.2,
    );
    canvas.drawPath(
      Path()
        ..arcTo(oval, _rad(109), _rad(-326), true)
        ..cubicTo(6.7, 18, 6.5, 19, 6, 20.2)
        ..lineTo(5.3, 21.9)
        ..cubicTo(5.1, 22.5, 5.5, 22.7, 6, 22.5)
        ..cubicTo(7.5, 22, 8.9, 21, 10.2, 20.3)
        ..close(),
      _dark,
    );
    for (final x in const [9.0, 13.45, 17.8]) {
      canvas.drawCircle(Offset(x, 12.75), 1.3, _dot);
    }
  }

  /// Not in his picture (after a driver accepted): a person with the cross.
  void _driver(Canvas canvas) {
    canvas
      ..drawCircle(const Offset(12.5, 8.4), 4.1, _dark)
      ..drawPath(
        Path()
          ..moveTo(4.9, 22.6)
          ..cubicTo(4.9, 18.2, 8.1, 15.6, 12.5, 15.6)
          ..cubicTo(13.4, 15.6, 14.3, 15.7, 15.1, 16),
        _dark,
      )
      ..drawLine(const Offset(4.9, 22.6), const Offset(14.2, 22.6), _dark);
    _cross(canvas);
  }

  static double _rad(double degrees) => degrees * math.pi / 180;

  @override
  bool shouldRepaint(_ReasonPainter old) =>
      old.code != code || old.detail != detail;
}
