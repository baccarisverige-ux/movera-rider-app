import 'package:flutter/material.dart';
import 'package:movera_rider/features/auth/presentation/widgets/auth_style.dart';
import 'package:movera_rider/features/auth/presentation/widgets/movera_wordmark.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The sign-in illustration of the rider look: the town with its sun and
/// clouds, trees, and the blue Movera car on the road (the same drawings as
/// city.svg and car0.svg in assets/images/rider_look).
///
/// Drawn on a 390x230 design canvas scaled to the available width and
/// anchored to the bottom, so it needs no image assets (the first screen of
/// the app has it in its first frame) and simply fills whatever height is
/// left above the sign-in card: when space is short the sky is trimmed and
/// the road stays. The page's own blue is behind it. The car eases in along
/// the road once (no endless animation, so tests can settle).
class AuthScene extends StatefulWidget {
  const AuthScene({super.key, this.storyProgress});

  final Animation<double>? storyProgress;

  static const designSize = Size(390, 230);

  /// Above everything of the town on the design canvas. Owner 2026-11-02: the sign-in picture shows the city
  /// skyline whole, so the scene is at least this tall.
  static const skylineTop = 86.0;

  /// Whether a scene of [size] shows the skyline's blocks whole.
  static bool showsSkyline(Size size) =>
      size.height + 0.5 >=
      (designSize.height - skylineTop) * size.width / designSize.width;

  /// Where a point of the design canvas lands in a scene of [size]: the
  /// canvas is scaled to the width and anchored to the bottom, as painted.
  static Offset designToLocal(Size size, Offset design) {
    final s = size.width / designSize.width;
    return Offset(
      design.dx * s,
      size.height - designSize.height * s + design.dy * s,
    );
  }

  /// The centre of the balloon in the person's hand, in a scene of [size].
  static Offset balloonCentre(Size size) =>
      designToLocal(size, _ScenePainter._balloon);

  /// The balloon's radius on the design canvas (BalloonFlight starts at it).
  static const balloonRadius = _ScenePainter._balloonRadius;

  @override
  State<AuthScene> createState() => _AuthSceneState();
}

class _AuthSceneState extends State<AuthScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drive = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.storyProgress != null) return;
    if (reduceMotion) {
      _drive.value = 1;
    } else if (_drive.status == AnimationStatus.dismissed) {
      _drive.forward();
    }
  }

  @override
  void dispose() {
    _drive.dispose();
    super.dispose();
  }

  double _storyCarProgress(double time) {
    double phase(double start, double end) =>
        ((time - start) / (end - start)).clamp(0.0, 1.0).toDouble();
    if (time < 0.43) {
      return 0.62 * Curves.easeInOutCubic.transform(phase(0.04, 0.43));
    }
    if (time < 0.64) {
      return 0.62; // Wait while the person boards.
    }
    return 0.62 + 0.38 * Curves.easeInOutCubic.transform(phase(0.64, 0.98));
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: widget.storyProgress ?? _drive,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _ScenePainter(
            car: widget.storyProgress == null
                ? Curves.easeOutCubic.transform(_drive.value)
                : _storyCarProgress(widget.storyProgress!.value),
            story: widget.storyProgress?.value,
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter({required this.car, this.story});

  /// 0..1 progress of the car along the road.
  final double car;
  final double? story;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / AuthScene.designSize.width;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Bottom-anchored: any height shortfall trims the sky, never the road.
    canvas.translate(0, size.height - AuthScene.designSize.height * s);
    canvas.scale(s);
    _paintTown(canvas);
    if (story != null) _paintPerson(canvas, story!);
    _paintCar(canvas, car);
    canvas.restore();
  }

  /// city.svg, 1206 x 400, over the full width at the bottom.
  static const _town = Size(1206, 400);

  void _paintTown(Canvas canvas) {
    canvas.save();
    final scale = AuthScene.designSize.width / _town.width;
    canvas.translate(0, AuthScene.designSize.height - _town.height * scale);
    canvas.scale(scale);
    Paint fill(Color color) => Paint()..color = color;
    final light = fill(const Color(0xFFC3D3E8));
    final dark = fill(const Color(0xFFB3C6DF));
    final white = fill(Colors.white);
    final yellow = fill(_yellow);
    void box(double x, double y, double w, double h, double r, Paint paint) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          paint,
        );
    void windows(double x, double y, int across, int down) {
      final glass = fill(const Color(0xFFEAF1FA));
      for (var i = 0; i < across; i++) {
        for (var k = 0; k < down; k++) {
          box(x + i * 30, y + k * 38, 14, 18, 3, glass);
        }
      }
    }

    // A house standing on the road, which begins at 330.
    void house(double x, double w, double h, Paint paint) =>
        box(x, 330 - h, w, h, 8, paint);
    void tree(double x, double h) {
      canvas.drawRect(
        Rect.fromLTWH(x - 4, 330 - h * .5, 8, h * .5),
        fill(const Color(0xFF7C93B2)),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, 330 - h * .68),
          width: h * .54,
          height: h * .72,
        ),
        fill(const Color(0xFF8FCFA4)),
      );
    }

    canvas.drawCircle(const Offset(1010, 96), 46, yellow);
    box(600, 86, 150, 34, 17, white);
    box(640, 64, 74, 50, 25, white);
    box(180, 52, 120, 28, 14, white);

    house(40, 110, 120, light);
    windows(62, 232, 3, 2);
    house(170, 86, 170, dark);
    windows(187, 182, 2, 3);
    canvas.drawPath(
      Path()
        ..addRect(const Rect.fromLTWH(300, 170, 70, 160))
        ..addPolygon(const [
          Offset(300, 170),
          Offset(335, 100),
          Offset(370, 170),
        ], true)
        ..addRect(const Rect.fromLTWH(331, 70, 8, 40)),
      light,
    );
    house(390, 130, 105, dark);
    windows(412, 246, 3, 2);
    house(700, 110, 130, light);
    windows(722, 222, 3, 2);
    canvas.drawPath(
      Path()
        ..addRect(const Rect.fromLTWH(840, 120, 64, 210))
        ..addPolygon(const [
          Offset(836, 120),
          Offset(908, 120),
          Offset(894, 86),
          Offset(850, 86),
        ], true)
        ..addRect(const Rect.fromLTWH(868.5, 44, 7, 42)),
      dark,
    );
    canvas.drawCircle(const Offset(872, 42), 8, yellow);
    windows(850, 146, 2, 4);
    house(930, 120, 96, light);
    windows(950, 254, 3, 1);
    house(1070, 96, 150, dark);
    windows(1088, 202, 2, 3);
    tree(560, 120);
    tree(670, 96);
    tree(20, 100);
    tree(1190, 110);

    canvas.drawRect(
      const Rect.fromLTWH(0, 328, 1206, 72),
      fill(RiderLook.slate),
    );
    final dash = fill(const Color(0xBFFFFFFF));
    for (var x = 0.0; x < _town.width; x += 94) {
      canvas.drawRect(Rect.fromLTWH(x, 363, 54, 6), dash);
    }
    canvas.restore();
  }

  static const _yellow = Color(0xFFFFE27A);

  void _paintPerson(Canvas canvas, double time) {
    double phase(double start, double end) =>
        ((time - start) / (end - start)).clamp(0.0, 1.0).toDouble();
    final boarding = Curves.easeInOut.transform(phase(0.47, 0.64));
    final personOpacity = 1 - phase(0.55, 0.64);
    if (personOpacity > 0) {
      canvas.save();
      // Move from the waiting spot toward the car door, then get inside.
      canvas.translate(-38 * boarding, _personDrop + 6 * boarding);
      final ink = Paint()
        ..color = AuthColors.ink.withValues(alpha: personOpacity)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(
        const Offset(284, 157),
        5,
        Paint()
          ..color = const Color(0xFFDBB994).withValues(alpha: personOpacity),
      );
      canvas.drawLine(const Offset(284, 163), const Offset(284, 181), ink);
      canvas.drawLine(const Offset(284, 167), const Offset(297, 169), ink);
      canvas.drawLine(const Offset(284, 169), const Offset(276, 177), ink);
      canvas.drawLine(const Offset(284, 181), const Offset(277, 192), ink);
      canvas.drawLine(const Offset(284, 181), const Offset(291, 191), ink);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(279, 164, 10, 16),
          const Radius.circular(3),
        ),
        Paint()..color = RiderLook.blue.withValues(alpha: personOpacity),
      );
      canvas.restore();
    }

    // The balloon waits in the hand until BalloonFlight takes it over at
    // the very same spot (owner round 3: one continuous flight).
    if (time >= _balloonRelease) return;
    canvas.drawLine(
      const Offset(297, 169 + _personDrop),
      _balloon + const Offset(0, 11),
      Paint()
        ..color = AuthColors.ink
        ..strokeWidth = 1,
    );
    paintMoveraBalloon(canvas, _balloon, _balloonRadius);
  }

  /// The person stands on the edge of the road.
  static const _personDrop = 15.0;

  /// Story time when the balloon leaves the hand (BalloonFlight.releaseAt).
  static const _balloonRelease = 0.44;

  /// The balloon's centre on the design canvas while it is in the hand.
  static const _balloon = Offset(304, 141);
  static const _balloonRadius = 11.0;

  void _paintCar(Canvas canvas, double progress) {
    // In the story: arrive at the person, pause for boarding, then continue
    // to the right. Without it the car stops where the approved picture has
    // it, a little left of the middle.
    final x = story == null ? 26 + 149.6 * progress : -48.8 + 443.6 * progress;
    canvas.save();
    canvas.translate(x, 221.3);
    // car0.svg: its middle is 90, its lowest line 144.
    canvas.scale(.4285);
    canvas.translate(-90, -144);
    final body = Path()
      ..moveTo(50, 66)
      ..relativeLineTo(10, -26)
      ..relativeCubicTo(2, -6, 7, -9, 13, -9)
      ..relativeLineTo(34, 0)
      ..relativeCubicTo(6, 0, 11, 3, 13, 9)
      ..relativeLineTo(10, 26)
      ..relativeCubicTo(10, 2, 16, 9, 16, 19)
      ..relativeLineTo(0, 36)
      ..lineTo(34, 121)
      ..lineTo(34, 85)
      ..relativeCubicTo(0, -10, 6, -17, 16, -19)
      ..close();
    Path wheels(double y, double h) => Path()
      ..addRect(Rect.fromLTWH(44, y, 20, h))
      ..addRect(Rect.fromLTWH(116, y, 20, h));
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void shape(Path path, Color fill, Color edge, double width) {
      canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(path, line(edge, width));
    }

    shape(body, Colors.white, Colors.white, 22);
    shape(wheels(118, 18), Colors.white, Colors.white, 22);
    shape(wheels(116, 20), RiderLook.ink, RiderLook.ink, 7);
    shape(body, RiderLook.blue, RiderLook.ink, 7);
    shape(
      Path()
        ..moveTo(62, 65)
        ..relativeLineTo(7, -19)
        ..relativeCubicTo(1, -3, 3, -4, 6, -4)
        ..relativeLineTo(30, 0)
        ..relativeCubicTo(3, 0, 5, 1, 6, 4)
        ..relativeLineTo(7, 19)
        ..close(),
      const Color(0xFFE4F3FF),
      RiderLook.ink,
      6,
    );
    for (final lamp in const [Offset(56, 88), Offset(124, 88)]) {
      canvas.drawCircle(lamp, 8, Paint()..color = _yellow);
      canvas.drawCircle(lamp, 8, line(RiderLook.ink, 5));
    }
    canvas.drawPath(
      Path()
        ..moveTo(76, 94)
        ..relativeCubicTo(4, 10, 24, 10, 28, 0),
      line(RiderLook.ink, 6),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.car != car || oldDelegate.story != story;
}

/// The blue balloon of [radius] at [centre]: round with a black outline, a
/// small tail below it and a shine, all fading with [body] (1 full, 0 the
/// plain dot of the wordmark), and a short string fading with [string].
void paintMoveraBalloon(
  Canvas canvas,
  Offset centre,
  double radius, {
  double string = 0,
  double body = 1,
}) {
  final width = radius / 6;
  Paint outline(double w) => Paint()
    ..color = RiderLook.ink.withValues(alpha: body)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round;
  if (string > 0) {
    canvas.drawLine(
      centre + Offset(0, radius),
      centre + Offset(radius * 0.25, radius * 2.6),
      Paint()
        ..color = AuthColors.ink.withValues(alpha: string)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
  }
  if (body > 0) {
    final tail = radius * 0.32 * body;
    final path = Path()
      ..moveTo(centre.dx, centre.dy + radius * 0.98)
      ..relativeLineTo(-tail, tail)
      ..relativeLineTo(tail * 2, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = RiderLook.blueText);
    canvas.drawPath(path, outline(width * 0.75));
  }
  canvas.drawCircle(
    centre,
    radius,
    Paint()..color = Color.lerp(MoveraPin.dotColor, RiderLook.blue, body)!,
  );
  if (body > 0) {
    canvas.drawCircle(centre, radius - width / 2, outline(width));
    canvas.drawCircle(
      centre + Offset(-radius * 0.32, -radius * 0.36),
      radius * 0.24,
      Paint()..color = const Color(0xFFE4F3FF).withValues(alpha: body),
    );
  }
}
