/// The moving drawings of the big card over the search (owner 2026-12-26:
/// "Okay, approve it. The video"; Rules plan/pictures/rider-account/
/// big-cards-moving-5.mp4). Every time, way and turning point is the one of
/// big-cards-moving-5.cjs beside it; the numbers are in the drawing's own
/// units (803 x 596).
///
/// Loaded as a deferred part: a visit of the web page does not wait for it.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Reads the drawings in their parts. A part is one line of the file:
/// `<g id="name">...</g>`.
Future<Map<RiderPicture, Widget Function(Animation<double>, bool)>> load(
  AssetBundle bundle,
) async {
  final [pay, plate] = await Future.wait([
    for (final name in const [
      'big_pay_in_the_car_moving',
      'big_check_the_plate_moving',
    ])
      _parts(bundle, riderLookAsset(name)),
  ]);
  return {
    RiderPicture.bigPayInTheCar: (seconds, cash) =>
        CustomPaint(painter: PayScenePainter(pay, seconds, cash: cash)),
    RiderPicture.bigCheckThePlate: (seconds, _) =>
        CustomPaint(painter: PlateScenePainter(plate, seconds)),
  };
}

final _part = RegExp(r'^<g id="(\w+)">.*</g>$', multiLine: true);

Future<Map<String, PictureInfo>> _parts(AssetBundle bundle, String file) async {
  final parts = _part.allMatches(await bundle.loadString(file)).toList();
  final read = await Future.wait([
    for (final part in parts)
      vg.loadPicture(
        SvgStringLoader(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 803 596">'
          '${part[0]}</svg>',
        ),
        null,
        clipViewbox: false,
      ),
  ]);
  return {for (final (i, part) in parts.indexed) part[1]!: read[i]};
}

double _part01(double x) => x.clamp(0, 1).toDouble();

/// Starts and ends softly.
double _soft(double x) {
  final v = _part01(x);
  return v * v * (3 - 2 * v);
}

/// Comes fast and lands softly.
double _land(double x) => 1 - math.pow(1 - _part01(x), 3).toDouble();

/// A little too far and back.
double _pop(double x) {
  final v = _part01(x) - 1;
  return 1 + 2.4 * v * v * v + 1.4 * v * v;
}

/// Up and down once while [x] goes from 0 to 1.
double _once(double x) => math.sin(math.pi * _part01(x));

const _ink = RiderLook.ink;
const _yellow = Color(0xFFFFE27A);
const _white = Color(0xFFFFFFFF);

Paint _fill(Color color, [double opacity = 1]) =>
    Paint()..color = color.withValues(alpha: _part01(opacity));

Paint _line(Color color, double width, [double opacity = 1]) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = color.withValues(alpha: _part01(opacity));

abstract class _ScenePainter extends CustomPainter {
  _ScenePainter(this.parts, this.seconds) : super(repaint: seconds);

  final Map<String, PictureInfo> parts;

  /// Since the picture began to come.
  final Animation<double> seconds;

  /// Where the drawing begins in its own height.
  double get top;

  void scene(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.max(size.width / 803, size.height / 596);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(
        (size.width - 803 * scale) / 2,
        (size.height - 596 * scale) / 2,
      )
      ..scale(scale)
      ..translate(0, -top);
    scene(canvas);
    canvas.restore();
  }

  void draw(Canvas canvas, String part) =>
      canvas.drawPicture(parts[part]!.picture);

  /// Moves by [x], [y], and turns and sizes round [about].
  void moved(
    Canvas canvas,
    void Function() what, {
    double x = 0,
    double y = 0,
    double turn = 0,
    double size = 1,
    Offset about = Offset.zero,
  }) {
    if (size <= 0) return;
    canvas
      ..save()
      ..translate(about.dx + x, about.dy + y)
      ..rotate(turn * math.pi / 180)
      ..scale(size)
      ..translate(-about.dx, -about.dy);
    what();
    canvas.restore();
  }

  /// A window whose light goes on and off.
  void window(Canvas canvas, double x, double y, Color color, double wave) =>
      canvas.drawRRect(
        RRect.fromLTRBR(x, y, x + 18, y + 27, const Radius.circular(4)),
        _fill(color, wave > -.2 ? 1 : .35),
      );

  /// The first [part] of [path] (0 to 1): a line that is being drawn.
  void drawn(Canvas canvas, Path path, double part, Paint paint) {
    if (part <= 0) return;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * part), paint);
    }
  }
}

/// The rider pays the driver: with notes ([cash]) or with the phone on the
/// card machine.
class PayScenePainter extends _ScenePainter {
  PayScenePainter(super.parts, super.seconds, {required this.cash});

  final bool cash;

  @override
  double get top => 112;

  static const _windows = [
    (3, 168.0, 290.0, _white),
    (10, 236.0, 242.0, _white),
    (17, 350.0, 110.0, _yellow),
    (24, 626.0, 220.0, _yellow),
    (31, 694.0, 172.0, _yellow),
    (38, 762.0, 124.0, _yellow),
  ];

  /// The lights of the street, out of focus.
  static const _lights = [
    (430.0, 300.0, 16.0, _white),
    (476.0, 316.0, 12.0, _yellow),
    (520.0, 296.0, 14.0, Color(0xFFF2705F)),
    (566.0, 312.0, 12.0, Color(0xFF8FE0A6)),
    (356.0, 312.0, 11.0, _yellow),
    (606.0, 322.0, 10.0, _white),
  ];

  static final _tick = Path()
    ..moveTo(44, 49)
    ..relativeLineTo(13, 13)
    ..relativeLineTo(25, -28);

  static final _waves = [
    Path()
      ..moveTo(470, 420)
      ..relativeQuadraticBezierTo(-20, -24, -14, -54),
    Path()
      ..moveTo(438, 438)
      ..relativeQuadraticBezierTo(-32, -38, -22, -86),
  ];

  @override
  void scene(Canvas canvas) {
    final t = seconds.value + (cash ? 3.5 : .1);
    // The hand with the notes comes, the driver takes them, it goes.
    final come = cash ? _land((t - 3.75) / .85) : 0.0;
    final grip = cash ? _once((t - 4.45) / .5) : 0.0;
    final give = cash ? _soft((t - 5.05) / .7) : 0.0;
    // The phone comes and taps the machine.
    final phone = cash ? 0.0 : _land((t - .55) / .9);
    final tap = _once((t - 1.55) / .32);
    final lift = -6 * tap + math.sin(t * 1.7) * 2;

    draw(canvas, 'back');
    for (final (i, x, y, color) in _windows) {
      window(canvas, x, y, color, math.sin(t * 1.1 + i));
    }
    for (final (i, (x, y, r, color)) in _lights.indexed) {
      canvas.drawCircle(
        Offset(
          x + math.sin(t * .7 + i * 1.7) * 9,
          y + math.cos(t * .9 + i) * 5,
        ),
        r,
        _fill(color, .6 + .35 * math.sin(t * 2.3 + i * 2)),
      );
    }
    draw(canvas, 'car');
    final nod =
        _once((t - 2.35) / .55) * 5 + (cash ? _once((t - 5.6) / .6) * 5 : 0);
    moved(
      canvas,
      () => draw(canvas, 'head'),
      turn: nod + math.sin(t * 1.3) * .7,
      about: const Offset(27.07, 360),
    );
    draw(canvas, 'driver');
    if (!cash) {
      moved(
        canvas,
        () {
          draw(canvas, 'machine');
          _machineTick(canvas, t);
          draw(canvas, 'keys');
        },
        x: -5 * tap,
        y: lift,
        about: const Offset(411.65, 706.41),
      );
    }
    final handX = (1 - come) * 420 + give * 430;
    final handY = (1 - come) * 230 + give * 250;
    if (cash) {
      moved(canvas, () => draw(canvas, 'handBack'), x: handX, y: handY);
      moved(
        canvas,
        () => draw(canvas, 'notes'),
        x: (1 - come) * 420 - 10 * give,
        y: (1 - come) * 230 - 7 * give + lift * give,
        turn: (1 - come) * 10 - 3 * give,
        about: const Offset(381.32, 571.55),
      );
    }
    moved(
      canvas,
      () => draw(canvas, 'thumb'),
      x: -5 * tap - 10 * grip,
      y: lift - 9 * grip,
    );
    if (cash) {
      moved(canvas, () => draw(canvas, 'handFront'), x: handX, y: handY);
      final ok = (t - 5.35) / .4;
      moved(
        canvas,
        () => draw(canvas, 'done'),
        size: ok > 0 ? _pop(ok) : 0,
        about: const Offset(468, 436),
      );
      return;
    }
    moved(
      canvas,
      () => draw(canvas, 'phone'),
      x: (1 - phone) * 330 - 20 * tap,
      y:
          (1 - phone) * 250 +
          10 * tap +
          math.sin(t * 2.1) * 3 * _part01(t - 2.2),
      turn: (1 - phone) * 14 - 3 * tap,
      about: const Offset(840, 740),
    );
    if (t <= 1.35 || t >= 3.2) return;
    for (final (i, wave) in _waves.indexed) {
      final v = ((t - 1.35) * 1.5 + (i == 0 ? 0 : .35)) % 1.4;
      if (v >= 1) continue;
      canvas.drawPath(
        wave.shift(Offset(-10 * v, 4 - 9 * v)),
        _line(_white, 10, math.sin(math.pi * v)),
      );
    }
  }

  void _machineTick(Canvas canvas, double t) {
    final part = _land((t - 1.95) / .35);
    if (part <= 0) return;
    canvas
      ..save()
      ..translate(372, 470)
      ..rotate(12 * math.pi / 180);
    moved(
      canvas,
      () => drawn(canvas, _tick, part, _line(const Color(0xFF2F9E57), 9)),
      size: 1 + .35 * _once((t - 1.95) / .5),
      about: const Offset(63, 48),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PayScenePainter old) =>
      old.cash != cash || old.seconds != seconds || old.parts != parts;
}

/// The car comes, its lights blink, the number plate glows and is right.
class PlateScenePainter extends _ScenePainter {
  PlateScenePainter(super.parts, super.seconds);

  @override
  double get top => 0;

  static const _windows = [
    (5, 16.0, 310.0, _yellow),
    (13, 84.0, 118.0, _yellow),
    (21, 118.0, 214.0, _white),
    (29, 682.0, 138.0, _white),
    (37, 750.0, 138.0, _yellow),
    (45, 388.0, 208.0, _yellow),
    (53, 456.0, 208.0, _yellow),
    (61, 554.0, 172.0, _white),
  ];

  static final _lamps = Path()
    ..moveTo(470, 286)
    ..relativeCubicTo(34, -6, 62, 2, 76, 26)
    ..relativeCubicTo(-26, 10, -56, 6, -78, -4)
    ..close()
    ..moveTo(846, 292)
    ..relativeCubicTo(-34, -4, -60, 6, -70, 26)
    ..relativeCubicTo(24, 8, 48, 6, 70, -2)
    ..close();

  static final _tick = Path()
    ..moveTo(12, 36)
    ..relativeLineTo(6, 6)
    ..relativeLineTo(11, -13);

  @override
  void scene(Canvas canvas) {
    final t = seconds.value * 1.2 + .1;
    final breath = math.sin(t * 1.9);

    draw(canvas, 'back');
    for (final (i, x, y, color) in _windows) {
      window(canvas, x, y, color, math.sin(t * 1.2 + i));
    }
    canvas.drawCircle(
      const Offset(66, 92),
      42 * (1 + .12 * math.sin(t * 2.6)),
      _fill(_yellow, .35 * (.75 + .25 * math.sin(t * 2.6))),
    );
    draw(canvas, 'lantern');

    final drive = _land((t - .1) / 1.35);
    final stop = (t - 1.05) / .55;
    moved(
      canvas,
      () => _car(canvas, t),
      x: (1 - drive) * 520,
      y: math.sin(t * 16) * 2 * (1 - drive),
      turn: -1.6 * _once(stop) * (1 - _part01(stop)),
      about: const Offset(383, 587.2),
    );
    moved(canvas, () => _rider(canvas, t, breath), y: breath * 1.6);

    final bubble = (t - 1.75) / .42;
    moved(
      canvas,
      () {
        draw(canvas, 'bubble');
        final ok = (t - 2.75) / .35;
        moved(
          canvas,
          () => draw(canvas, 'done'),
          size: ok > 0 ? _pop(ok) : 0,
          about: const Offset(600, 152),
        );
      },
      size: bubble > 0 ? _pop(bubble) : 0,
      about: const Offset(449.2, 270),
    );
  }

  void _car(Canvas canvas, double t) {
    draw(canvas, 'taxi');
    canvas
      ..save()
      ..translate(-116, 100)
      ..scale(1.2);
    final flash = math.max(_once((t - 1.6) / .22), _once((t - 1.92) / .22));
    if (flash > .05) {
      canvas.drawPath(
        _lamps,
        _fill(_yellow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 18 * flash),
      );
    }
    canvas
      ..drawPath(
        _lamps,
        _fill(
          flash > .1
              ? Color.fromARGB(
                  255,
                  255,
                  (226 + 29 * flash).round(),
                  (122 + 110 * flash).round(),
                )
              : _yellow,
        ),
      )
      ..drawPath(_lamps, _line(_ink, 5))
      ..restore();
    draw(canvas, 'grille');

    final glow = math.max(_once((t - 2.35) / .6), .6 * _once((t - 3.1) / .6));
    canvas
      ..save()
      ..translate(-116, 100)
      ..scale(1.2);
    moved(
      canvas,
      () {
        if (glow > .03) {
          final plate = RRect.fromLTRBR(
            585,
            339,
            737,
            381.5,
            const Radius.circular(9),
          );
          for (final wide in const [11.2, 10.0, 5.0]) {
            canvas.drawRRect(
              plate,
              _fill(const Color(0xFF2D9CFF))
                ..maskFilter = MaskFilter.blur(BlurStyle.normal, wide * glow),
            );
          }
        }
        draw(canvas, 'plate');
      },
      size: 1 + .16 * glow,
      about: const Offset(661, 360.25),
    );
    canvas.restore();
  }

  void _rider(Canvas canvas, double t, double breath) {
    /// A part that hangs or is held, in the rider's own measure.
    void own(double turn, Offset about, void Function() what) {
      canvas
        ..save()
        ..translate(-20, 74)
        ..scale(1.29);
      moved(canvas, what, turn: turn, about: about);
      canvas.restore();
    }

    draw(canvas, 'rider');
    own(
      breath * 1.6 - 2.5 * _once(t - .5),
      const Offset(166.89, 92),
      () => draw(canvas, 'hair'),
    );
    draw(canvas, 'strands');
    own(
      math.sin(t * 2) * 2.6,
      const Offset(114, 200),
      () => draw(canvas, 'bag'),
    );
    draw(canvas, 'arm');
    own(-5 * _once((t - 1.6) / .6), const Offset(329.58, 247.4), () {
      draw(canvas, 'phone');
      canvas
        ..save()
        ..translate(320, 170)
        ..rotate(16 * math.pi / 180);
      drawn(canvas, _tick, _land((t - 2.75) / .3), _line(_white, 5));
      canvas.restore();
    });
    draw(canvas, 'finger');
  }

  @override
  bool shouldRepaint(PlateScenePainter old) =>
      old.seconds != seconds || old.parts != parts;
}
