import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// The support robot on the menu (owner, "New rider design", films
/// robot-close and robot-screen): it closes and opens its eyes, looks left
/// and right, smiles, turns its head once around, waves, and a small bubble
/// says "Hey" and stays; after that it blinks every three seconds. With the
/// phone's "reduce motion" it stands still, the bubble beside it.
class MenuRobot extends StatefulWidget {
  const MenuRobot({super.key, this.bubble = true});

  /// Large text needs the bubble's room.
  final bool bubble;

  /// Off in widget tests, so that `pumpAndSettle` settles; the robot's own
  /// tests switch it on.
  static bool moves = true;

  static const String still = 'assets/images/menu/menu_support_robot.png';
  static const String hey = 'assets/images/menu/menu_robot_hey.webp';
  static const String parts = 'assets/images/menu/menu_robot_parts.webp';
  static const String turn = 'assets/images/menu/menu_robot_turn.webp';

  /// The film's drawing: 880 units are 176 pixels of the 1206 wide picture.
  static const double units = 880;
  static const double size = 176 / 3;

  /// The round itself.
  static const double round = 54;

  /// The bubble's place beside the still robot, from the drawing's corner,
  /// in points: its tail ends at the round's upper left.
  static Rect heyAt(double grow, double dy) {
    const unit = .37 / 3;
    final tail = Offset((964 - 941) / 3, (1374 - 1310 + dy) / 3);
    final k = unit * grow;
    return Rect.fromLTWH(
      tail.dx - (616 - 140) * k,
      tail.dy - (286 - 80) * k,
      516 * k,
      282 * k,
    );
  }

  @override
  State<MenuRobot> createState() => _MenuRobotState();
}

class _MenuRobotState extends State<MenuRobot>
    with SingleTickerProviderStateMixin {
  final _seconds = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(
    (at) => _seconds.value = at.inMicroseconds / 1e6,
  );
  final _images = <String, ui.Image>{};
  final _asked = <(ImageStream, ImageStreamListener)>[];

  /// It does not move at all: the bubble is there from the start.
  bool _still = false;

  bool get _ready => _images.length == 3;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final moves = MenuRobot.moves && !MediaQuery.disableAnimationsOf(context);
    _still = !moves;
    if (!moves) {
      _ticker.stop();
      return;
    }
    if (_asked.isEmpty) {
      for (final name in const [
        MenuRobot.parts,
        MenuRobot.turn,
        MenuRobot.hey,
      ]) {
        final stream = AssetImage(
          name,
        ).resolve(createLocalImageConfiguration(context));
        final listener = ImageStreamListener((info, _) {
          _images.remove(name)?.dispose();
          _images[name] = info.image;
          _start();
        }, onError: (_, _) {}); // Without its pictures it stands still.
        _asked.add((stream, listener));
        stream.addListener(listener);
      }
    }
    _start();
  }

  void _start() {
    if (!mounted || !_ready || _ticker.isActive) return;
    if (!MenuRobot.moves || MediaQuery.disableAnimationsOf(context)) return;
    _ticker.start();
    setState(() {});
  }

  @override
  void dispose() {
    for (final (stream, listener) in _asked) {
      stream.removeListener(listener);
    }
    for (final image in _images.values) {
      image.dispose();
    }
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: MenuRobot.size,
      child: _ticker.isActive
          ? RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('menu-robot-moving'),
                painter: MenuRobotPainter(
                  seconds: _seconds,
                  parts: _images[MenuRobot.parts]!,
                  turn: _images[MenuRobot.turn]!,
                  hey: widget.bubble ? _images[MenuRobot.hey] : null,
                ),
              ),
            )
          : Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Image.asset(
                    MenuRobot.still,
                    key: const ValueKey('menu-support-robot'),
                    width: MenuRobot.round,
                    height: MenuRobot.round,
                  ),
                ),
                if (widget.bubble && _still)
                  Positioned.fromRect(
                    rect: MenuRobot.heyAt(1, 0),
                    child: Image.asset(
                      MenuRobot.hey,
                      key: const ValueKey('menu-robot-hey'),
                      fit: BoxFit.fill,
                    ),
                  ),
              ],
            ),
    ),
  );
}

/// The film's timetable, in seconds from the menu's opening.
@visibleForTesting
abstract final class MenuRobotFilm {
  static double smooth(double x) {
    final v = clampDouble(x, 0, 1);
    return v * v * (3 - 2 * v);
  }

  static double _bump(double t, double a, double b, [double e = .28]) =>
      smooth((t - a) / e) * (1 - smooth((t - b) / e));

  /// The head's lean, in degrees against the clock.
  static double lean(double t) =>
      -5.5 * _bump(t, 1, 1.9, .4) +
      5.5 * _bump(t, 2.3, 3.2, .4) +
      3.5 * math.sin((t - 3.9) * 9) * _bump(t, 3.9, 4.9, .25) +
      4 * _bump(t, 6.9, 8.7, .35);

  /// Where the eyes look: left, then right.
  static double look(double t) =>
      -17 * _bump(t, 1, 1.9) + 17 * _bump(t, 2.3, 3.2);

  static double smile(double t) =>
      math.max(_bump(t, 3.7, 5, .25), _bump(t, 6.6, 9, .25));

  /// How far the eyelids are down: at .5 and 2.12, then every three seconds.
  static double lids(double t) {
    final near = t < 10.5
        ? math.min((t - .5).abs(), (t - 2.12).abs())
        : ((t + 1.5) % 3 - 1.5).abs();
    return smooth(1 - near / .13);
  }

  static const double turnFrom = 5.25;
  static const double turnTime = 1.15;

  /// The picture of the turning head, 1 to 68; 0 while it looks at you.
  static int turnPicture(double t) {
    final i = ((t - turnFrom) * 60).round();
    return i >= 1 && i <= 68 ? i : 0;
  }

  static double arm(double t) =>
      smooth((t - 6.55) / .45) * (1 - smooth((t - 8.95) / .5));

  /// The arm's own turn, in degrees.
  static double wave(double t, double up) =>
      -150 +
      113 * up +
      15 * math.sin((t - 7) * 2 * math.pi * 1.7) * _bump(t, 6.95, 8.75, .2);

  static const double heyFrom = 6.95;

  static double heyShown(double t) => smooth((t - heyFrom) / .14);

  /// The bubble jumps up a little too large and settles.
  static double heyGrow(double t) {
    final u = clampDouble((t - heyFrom) / .5, 0, 1);
    if (u >= 1) return 1;
    final w = u - 1;
    return (1 + 2.2 * w * w * w + 1.2 * w * w) * .9 + .1;
  }
}

@visibleForTesting
class MenuRobotPainter extends CustomPainter {
  MenuRobotPainter({
    required this.seconds,
    required this.parts,
    required this.turn,
    required this.hey,
  }) : super(repaint: seconds);

  final ValueListenable<double> seconds;
  final ui.Image parts;
  final ui.Image turn;
  final ui.Image? hey;

  // Where each part is in the picture of the parts, and in the drawing.
  static const _ground = Rect.fromLTWH(460, 140, 88, 88);
  static const _head = Rect.fromLTWH(0, 0, 232, 216);
  static const _headAt = Rect.fromLTRB(150, 110, 730, 650);
  static const _body = Rect.fromLTWH(240, 0, 208, 120);
  static const _bodyNoArm = Rect.fromLTWH(240, 124, 208, 120);
  static const _bodyAt = Rect.fromLTRB(180, 580, 700, 880);
  static const _glow = Rect.fromLTWH(460, 0, 120, 64);
  static const _eyes = Rect.fromLTWH(460, 68, 120, 64);
  static const _eyesAt = Rect.fromLTRB(290, 362, 590, 522);
  static const _arm = Rect.fromLTWH(0, 260, 240, 240);
  static const _armShadow = Rect.fromLTWH(250, 260, 120, 120);
  static const _armAt = Rect.fromLTWH(0, 0, 800, 800);

  static const _mint = Color(0xFF8DEDC9);

  void _put(Canvas canvas, Rect from, Rect to, {double a = 1, BlendMode? how}) {
    if (a <= 0) return;
    canvas.drawImageRect(
      parts,
      from.deflate(.5),
      to.deflate(.5 * to.width / from.width),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, a)
        ..blendMode = how ?? BlendMode.srcOver,
    );
  }

  /// A light that runs out softly from [center], the strongest at [at].
  static void _light(
    Canvas canvas,
    Offset center,
    Color color,
    double strength,
    double at,
    double wide,
  ) {
    final end = at + 3 * wide;
    const n = 16;
    canvas.drawCircle(
      center,
      end,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          end,
          [
            for (var i = 0; i <= n; i++)
              color.withValues(
                alpha:
                    strength *
                    math.exp(-math.pow((end * i / n - at) / wide, 2)),
              ),
          ],
          [for (var i = 0; i <= n; i++) i / n],
        ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = seconds.value;
    canvas
      ..save()
      ..scale(size.width / MenuRobot.units);
    const middle = Offset(440, 440);
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: middle, radius: 404)));
    _put(
      canvas,
      _ground,
      const Rect.fromLTWH(0, 0, MenuRobot.units, MenuRobot.units),
    );
    final breath = math.sin(2 * math.pi * t / 3.2333);
    final pulse = .5 + .5 * math.sin(2 * math.pi * t / 1.6167);
    void asHead(VoidCallback draw) {
      canvas
        ..save()
        ..translate(440, 632 - 3.5 * breath - 2)
        ..rotate(-MenuRobotFilm.lean(t) * math.pi / 180)
        ..translate(-440, -632);
      draw();
      canvas.restore();
    }

    asHead(
      () => _light(
        canvas,
        const Offset(440, 147),
        const Color(0xFFA0FFCD),
        .2 + .45 * pulse,
        0,
        (26 + 10 * pulse) * math.sqrt2,
      ),
    );
    final up = MenuRobotFilm.arm(t);
    final armIn = MenuRobotFilm.smooth(up / .08);
    if (up > .001) {
      canvas
        ..save()
        ..translate(268, 706)
        ..rotate(MenuRobotFilm.wave(t, up) * math.pi / 180)
        ..scale(.47)
        ..translate(-400, -720);
      _put(canvas, _armShadow, _armAt, a: .16 * armIn);
      _put(canvas, _arm, _armAt, a: armIn);
      canvas.restore();
    }
    canvas
      ..save()
      ..translate(0, -1.2 * breath);
    if (armIn > 0) _put(canvas, _bodyNoArm, _bodyAt);
    _put(canvas, _body, _bodyAt, a: 1 - armIn);
    _light(
      canvas,
      const Offset(440, 748),
      const Color(0xFF96FFCD),
      .15 + .4 * pulse,
      41,
      9 + 5 * pulse,
    );
    canvas.restore();
    final turned = MenuRobotFilm.turnPicture(t);
    asHead(() {
      if (turned > 0) {
        canvas.drawImageRect(
          turn,
          Rect.fromLTWH(turned % 10 * 145, turned ~/ 10 * 135, 145, 135),
          _headAt,
          Paint()..filterQuality = FilterQuality.medium,
        );
      } else {
        _put(canvas, _head, _headAt);
        _face(canvas, t);
      }
    });
    canvas.restore();
    final bubble = hey;
    final shown = MenuRobotFilm.heyShown(t);
    if (bubble != null && shown > 0) {
      final at = MenuRobot.heyAt(
        MenuRobotFilm.heyGrow(t),
        2.2 * math.sin(t * 3),
      );
      const points = MenuRobot.units / MenuRobot.size;
      canvas.drawImageRect(
        bubble,
        Offset.zero & Size(bubble.width * 1.0, bubble.height * 1.0),
        Rect.fromLTWH(
          at.left * points,
          at.top * points,
          at.width * points,
          at.height * points,
        ),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, shown),
      );
    }
    canvas.restore();
  }

  void _face(Canvas canvas, double t) {
    final dx = MenuRobotFilm.look(t);
    final lids = MenuRobotFilm.lids(t);
    final closed = MenuRobotFilm.smooth((lids - .25) / .5);
    final at = _eyesAt.shift(Offset(dx, 0));
    void eyes(double a) {
      _put(canvas, _glow, at, a: a, how: BlendMode.plus);
      _put(canvas, _eyes, at, a: a);
    }

    if (lids <= .01) {
      eyes(1);
    } else {
      final open = Path();
      for (final x in [361 + dx, 519 + dx]) {
        final w = 29 + 2 * lids;
        final below = <Offset>[];
        for (var i = 0; i <= 24; i++) {
          final u = -1 + i / 12;
          final r = math.sqrt(math.max(0, 1 - u * u));
          final thick = 5.4 * math.sqrt(math.max(0, 1 - math.pow(u.abs(), 6)));
          final line = 444 + 15 * r;
          final top = (442 - 44 * r) * (1 - lids) + (line - thick) * lids;
          final end = (442 + 44 * r) * (1 - lids) + (line + thick) * lids;
          i == 0 ? open.moveTo(x - w, top) : open.lineTo(x + w * u, top);
          below.add(Offset(x + w * u, end));
        }
        for (final p in below.reversed) {
          open.lineTo(p.dx, p.dy);
        }
        open.close();
      }
      canvas
        ..save()
        ..clipPath(open);
      eyes(1 - closed);
      canvas.restore();
      if (closed > 0) _shine(canvas, open, closed);
    }
    final smile = MenuRobotFilm.smile(t);
    if (smile > .02) {
      _shine(
        canvas,
        Path()..addArc(
          Rect.fromCenter(
            center: Offset(440 + dx, 480),
            width: 2 * (12 + 22 * smile),
            height: 2 * (3 + 19 * smile),
          ),
          15 * math.pi / 180,
          150 * math.pi / 180,
        ),
        math.min(1, smile * 1.8),
        stroke: 11,
      );
    }
  }

  /// A mint line with its light on the dark glass.
  static void _shine(Canvas canvas, Path path, double a, {double stroke = 0}) {
    Paint paint(Color color) => Paint()
      ..color = color
      ..style = stroke > 0 ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(
        path,
        paint(Color.fromRGBO(18, 70, 45, a))
          ..blendMode = BlendMode.plus
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
      )
      ..drawPath(path, paint(_mint.withValues(alpha: a)));
  }

  @override
  bool shouldRepaint(MenuRobotPainter old) =>
      old.parts != parts || old.turn != turn || old.hey != hey;
}
