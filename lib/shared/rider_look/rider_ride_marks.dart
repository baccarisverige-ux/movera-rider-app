import 'package:flutter/material.dart';

import 'rider_look_colors.dart';

/// The marks of the ride pages (call, chat, more, on trip, the
/// driver's star), drawn on a 24 x 24 field.
enum RiderRideMark {
  call(_call),
  chat(_chat),
  more(_more, filled: true),
  onTrip(_onTrip, filled: true),
  star(_star, filled: true);

  const RiderRideMark(this._path, {this.filled = false});

  final Path Function() _path;
  final bool filled;
}

Path _call() => Path()
  ..moveTo(6, 3.5)
  ..relativeLineTo(3, 0)
  ..relativeLineTo(1.5, 4.5)
  ..relativeLineTo(-2, 1.5)
  ..relativeArcToPoint(
    const Offset(6, 6),
    radius: const Radius.circular(12),
    clockwise: false,
  )
  ..relativeLineTo(1.5, -2)
  ..relativeLineTo(4.5, 1.5)
  ..relativeLineTo(0, 3)
  ..relativeArcToPoint(const Offset(-2, 2), radius: const Radius.circular(2))
  ..arcToPoint(const Offset(4, 5.5), radius: const Radius.circular(15.5))
  ..relativeArcToPoint(const Offset(2, -2), radius: const Radius.circular(2))
  ..close();

Path _chat() => Path()
  ..moveTo(4, 4)
  ..lineTo(20, 4)
  ..lineTo(20, 17)
  ..lineTo(8, 17)
  ..lineTo(4, 21)
  ..close();

Path _more() => Path()
  ..addOval(Rect.fromCircle(center: const Offset(5, 12), radius: 2.3))
  ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 2.3))
  ..addOval(Rect.fromCircle(center: const Offset(19, 12), radius: 2.3));

Path _onTrip() => Path()
  ..moveTo(12, 2)
  ..lineTo(20, 22)
  ..lineTo(12, 17)
  ..lineTo(4, 22)
  ..close();

Path _star() => Path()
  ..addPolygon(const [
    Offset(12, 2),
    Offset(15, 8.6),
    Offset(22.2, 9.4),
    Offset(16.8, 14.3),
    Offset(18.3, 21.4),
    Offset(12, 17.8),
    Offset(5.7, 21.4),
    Offset(7.2, 14.3),
    Offset(1.8, 9.4),
    Offset(9, 8.6),
  ], true);

class RiderRideMarkIcon extends StatelessWidget {
  const RiderRideMarkIcon(this.mark, {super.key, this.size = 18, this.color});

  final RiderRideMark mark;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _MarkPainter(mark, color ?? RiderLook.ink),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark, this.color);

  final RiderRideMark mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      mark._path(),
      Paint()
        ..color = color
        ..style = mark.filled ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.mark != mark || old.color != color;
}
