import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The picture of the AI (approved film support-ai-5.mp4; drawn on 120 x 120).
/// It moves only while it writes, and not when the phone asks for less motion.
class SupportRobot extends StatefulWidget {
  const SupportRobot({super.key, required this.size, this.writing = false});

  final double size;
  final bool writing;

  @override
  State<SupportRobot> createState() => _SupportRobotState();
}

class _SupportRobotState extends State<SupportRobot>
    with SingleTickerProviderStateMixin, SupportWritingClock {
  @override
  bool get writes => widget.writing;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: ClipOval(
        key: const ValueKey('support-robot'),
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _Robot(seconds),
        ),
      ),
    ),
  );
}

/// Seconds that go on while something is written; still otherwise.
mixin SupportWritingClock<W extends StatefulWidget>
    on State<W>, SingleTickerProviderStateMixin<W> {
  static const _long = 3600.0;
  late final AnimationController seconds = AnimationController(
    vsync: this,
    upperBound: _long,
    duration: const Duration(hours: 1),
    animationBehavior: AnimationBehavior.preserve,
  );

  bool get writes;

  void _follow() {
    if (writes && !MediaQuery.disableAnimationsOf(context)) {
      if (!seconds.isAnimating) seconds.repeat();
    } else {
      seconds
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(W oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  @override
  void dispose() {
    seconds.dispose();
    super.dispose();
  }
}

class _Robot extends CustomPainter {
  _Robot(this.seconds) : super(repaint: seconds);

  final Animation<double> seconds;

  static const _blue = Color(0xFF048BFF);
  static const _metal = Color(0xFF9FB1C6);

  static Paint _down(Rect box, int from, int to) =>
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(from), Color(to)],
        ).createShader(box);

  static RRect _round(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    canvas.scale(size.width / 120);
    const all = Rect.fromLTWH(0, 0, 120, 120);
    final blue = Paint()..color = _blue;
    canvas.drawRect(all, _down(all, 0xFFCFE7FF, 0xFF8FC6FF));
    // The body, with the pin of Movera on it.
    canvas
      ..drawPath(
        Path()
          ..moveTo(24, 122)
          ..cubicTo(24, 100, 39, 89, 60, 89)
          ..cubicTo(81, 89, 96, 100, 96, 122)
          ..close(),
        _down(const Rect.fromLTWH(24, 89, 72, 33), 0xFFFFFFFF, 0xFFDCE5F0),
      )
      ..drawPath(
        Path()
          ..moveTo(60, 114)
          ..cubicTo(56, 110, 51.5, 105.7, 51.5, 101)
          ..arcToPoint(
            const Offset(68.5, 101),
            radius: const Radius.circular(8.5),
          )
          ..cubicTo(68.5, 105.7, 64, 110, 60, 114)
          ..close(),
        blue,
      )
      ..drawCircle(const Offset(60, 101), 3.3, Paint()..color = Colors.white)
      ..drawRRect(_round(51, 80, 18, 13, 4), Paint()..color = _metal);
    // The head nods and turns a little.
    canvas
      ..save()
      ..translate(60, 48 - 2.2 * math.sin(t * 4).abs())
      ..rotate(4 * math.sin(t * 2.6) * math.pi / 180)
      ..translate(-60, -48)
      ..drawLine(
        const Offset(60, 30),
        const Offset(60, 19),
        Paint()
          ..color = _metal
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(const Offset(60, 16), 5 * (1 + .35 * math.sin(t * 8)), blue)
      ..drawRRect(_round(19, 45, 13, 24, 6.5), blue)
      ..drawRRect(_round(88, 45, 13, 24, 6.5), blue)
      ..drawRRect(
        _round(26, 29, 68, 56, 25),
        _down(const Rect.fromLTWH(26, 29, 68, 56), 0xFFFFFFFF, 0xFFDCE5F0),
      )
      ..drawRRect(
        _round(34, 39, 52, 35, 16.5),
        _down(const Rect.fromLTWH(34, 39, 52, 35), 0xFF232A36, 0xFF0C1017),
      );
    // The eyes look to the sides and blink.
    final eyes = Paint()..color = const Color(0xFF6CC4FF);
    final high = t % 2.4 > 2.26 ? 14 * .12 : 14.0;
    final aside = 3.5 * math.sin(t * 3.2);
    for (final x in const [45.5, 66.5]) {
      canvas.drawRRect(_round(x + aside, 56 - high / 2, 8, high, 4), eyes);
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(41, 44)
          ..cubicTo(45, 41, 50, 40.7, 55, 40.7),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x38FFFFFF)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Robot old) => old.seconds != seconds;
}
