import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/small_globe_land.dart';

/// Set pickup's satellite button (owner 2026-12-23, decisions 171 to 179): a
/// small Earth in soft blue and green beside the Google logo. It turns slowly
/// all the time, one round in about 26 seconds.
///
/// Light on the phone: a timer of [framesPerSecond] (not every screen frame)
/// tells only the painter, inside its own repaint boundary; nothing is
/// built again. It stands still with "reduce motion", in the background, when
/// its screen is covered, and while [still] says so.
class SmallGlobe extends StatefulWidget {
  const SmallGlobe({super.key, this.size = pictureSize, this.still});

  /// The picture's width and height (its shadow included).
  static const double pictureSize = 25.65;

  /// The Earth itself in that picture: its width, its left edge, and its
  /// middle over the picture's lower edge.
  static const double earthDiameter = pictureSize * 92 / 116;
  static const double earthLeft = pictureSize * 12 / 116;
  static const double middleUp = pictureSize * 62 / 116;

  /// Slow enough that a step is less than half a screen pixel.
  static const int framesPerSecond = 20;
  static const double degreesPerSecond = 14;

  final double size;

  /// True: the globe waits (on the web while the map moves).
  final ValueListenable<bool>? still;

  @override
  State<SmallGlobe> createState() => SmallGlobeState();
}

class SmallGlobeState extends State<SmallGlobe> with WidgetsBindingObserver {
  final ValueNotifier<double> _turn = ValueNotifier<double>(0);
  Timer? _timer;
  bool _shown = true;
  bool _awake = true;

  /// Tests: whether it turns, and how far it has turned.
  bool get turning => _timer != null;
  double get turned => _turn.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = WidgetsBinding.instance.lifecycleState;
    _awake = now == null || now == AppLifecycleState.resumed;
    widget.still?.addListener(_sync);
  }

  @override
  void didUpdateWidget(SmallGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.still == widget.still) return;
    oldWidget.still?.removeListener(_sync);
    widget.still?.addListener(_sync);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (!_shown || !_awake || (widget.still?.value ?? false)) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    const step = SmallGlobe.degreesPerSecond / SmallGlobe.framesPerSecond;
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 1000 ~/ SmallGlobe.framesPerSecond),
      (_) => _turn.value = (_turn.value + step) % 360,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.still?.removeListener(_sync);
    _timer?.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: SmallGlobePainter(_turn),
    ),
  );
}

/// The picture's own numbers: 112 x 116 points, the Earth 46 around 50, 50.
class SmallGlobePainter extends CustomPainter {
  SmallGlobePainter(this.turn) : super(repaint: turn);

  final ValueListenable<double> turn;

  static const Offset _middle = Offset(50, 50);
  static const double _r = 46;
  static final Rect _earth = Rect.fromCircle(center: _middle, radius: _r);

  static final Paint _shadow = Paint()
    ..shader = const RadialGradient(
      colors: [
        Color(0x521B2A3F),
        Color(0x521B2A3F),
        Color(0x291B2A3F),
        Color(0x081B2A3F),
        Color(0x001B2A3F),
      ],
      stops: [0, .68, .81, .93, 1],
    ).createShader(Rect.fromCircle(center: const Offset(50, 55), radius: 57));
  static final Paint _sea = Paint()
    ..shader = const RadialGradient(
      center: Alignment(-.28, -.44),
      radius: .82,
      colors: [Color(0xFF7DB7EA), Color(0xFF74B0E6), Color(0xFF5A9AD6)],
      stops: [0, .55, 1],
    ).createShader(_earth);
  static final Paint _land = Paint()
    ..shader = const RadialGradient(
      colors: [Color(0xFFB4DDB4), Color(0xFFABD7AC), Color(0xFF93C597)],
      stops: [0, .55, 1],
    ).createShader(Rect.fromCircle(center: const Offset(36, 28), radius: 76));
  static final Paint _landEdge = Paint()..color = const Color(0x4023405F);
  static final Paint _edge = Paint()
    ..shader = const RadialGradient(
      center: Alignment(-.16, -.24),
      radius: .62,
      colors: [Color(0x0010233F), Color(0x4210233F)],
      stops: [.62, 1],
    ).createShader(_earth);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 116;
    canvas
      ..save()
      ..translate((size.width - 112 * scale) / 2, 0)
      ..scale(scale)
      ..translate(6, 4)
      ..drawCircle(const Offset(50, 55), 57, _shadow)
      ..drawCircle(_middle, _r, _sea);
    final land = landPath(turn.value);
    canvas
      ..save()
      ..clipPath(Path()..addOval(_earth))
      ..drawPath(land.shift(const Offset(.6, 1.6)), _landEdge)
      ..drawPath(land, _land)
      ..restore()
      ..drawCircle(_middle, _r, _edge)
      ..restore();
  }

  @override
  bool shouldRepaint(SmallGlobePainter oldDelegate) => oldDelegate.turn != turn;

  /// Every coast as points on the round Earth (x, y, z), worked out once.
  static final List<Float64List> _coasts = [
    for (final coast in smallGlobeLand) _onEarth(coast),
  ];

  static Float64List _onEarth(List<int> coast) {
    const rad = math.pi / 1800;
    final out = Float64List(coast.length ~/ 2 * 3);
    for (var i = 0, o = 0; i < coast.length; i += 2, o += 3) {
      final lng = coast[i] * rad;
      final lat = coast[i + 1] * rad;
      out[o] = math.cos(lat) * math.cos(lng);
      out[o + 1] = math.cos(lat) * math.sin(lng);
      out[o + 2] = math.sin(lat);
    }
    return out;
  }

  /// The land on the side we see, [turned] degrees after the start (the
  /// Atlantic with Europe and Africa, tipped a little as in the picture).
  static Path landPath(double turned) {
    const rad = math.pi / 180;
    final a = (-14 + turned) * rad;
    final ca = math.cos(a), sa = math.sin(a);
    final cp = math.cos(-30 * rad), sp = math.sin(-30 * rad);
    final cg = math.cos(8 * rad), sg = math.sin(8 * rad);
    final path = Path();
    for (final coast in _coasts) {
      final n = coast.length ~/ 3;
      final x = Float64List(n), y = Float64List(n), z = Float64List(n);
      var seen = 0;
      for (var i = 0; i < n; i++) {
        final px = coast[i * 3], py = coast[i * 3 + 1], pz = coast[i * 3 + 2];
        final rx = px * ca - py * sa;
        final ry = px * sa + py * ca;
        final k = pz * cp + rx * sp;
        x[i] = ry * cg - k * sg;
        y[i] = -(k * cg + ry * sg);
        z[i] = rx * cp - pz * sp;
        if (z[i] > 0) seen++;
      }
      if (seen == 0) continue;
      if (seen < n) {
        _addCut(path, x, y, z);
        continue;
      }
      path.moveTo(50 + _r * x[0], 50 + _r * y[0]);
      for (var i = 1; i < n; i++) {
        path.lineTo(50 + _r * x[i], 50 + _r * y[i]);
      }
      path.close();
    }
    return path;
  }

  /// A coast that goes round the edge: each seen stretch, joined along the
  /// edge to the next one with the land on the right hand (clockwise).
  static void _addCut(Path path, Float64List x, Float64List y, Float64List z) {
    final n = x.length;
    double edgeAt(int from, int to) {
      final t = z[from] / (z[from] - z[to]);
      return math.atan2(
        y[from] + (y[to] - y[from]) * t,
        x[from] + (x[to] - x[from]) * t,
      );
    }

    Offset onEdge(double angle) =>
        Offset(50 + _r * math.cos(angle), 50 + _r * math.sin(angle));

    final stretches = <({double start, double end, List<Offset> points})>[];
    for (var i = 0; i < n; i++) {
      final next = (i + 1) % n;
      if (z[i] > 0 || z[next] <= 0) continue;
      final points = <Offset>[];
      var at = next;
      while (z[at] > 0) {
        points.add(Offset(50 + _r * x[at], 50 + _r * y[at]));
        at = (at + 1) % n;
      }
      stretches.add((
        start: edgeAt(i, next),
        end: edgeAt((at - 1 + n) % n, at),
        points: points,
      ));
    }
    final left = List<bool>.filled(stretches.length, true);
    for (var first = 0; first < stretches.length; first++) {
      if (!left[first]) continue;
      final from = onEdge(stretches[first].start);
      path.moveTo(from.dx, from.dy);
      var at = first;
      while (left[at]) {
        left[at] = false;
        for (final p in stretches[at].points) {
          path.lineTo(p.dx, p.dy);
        }
        final end = stretches[at].end;
        path.lineTo(onEdge(end).dx, onEdge(end).dy);
        var best = first;
        var way = double.infinity;
        for (var i = 0; i < stretches.length; i++) {
          var d = (stretches[i].start - end) % (2 * math.pi);
          // A tip that only just looks over the edge may end a hair before
          // it began: no way at all, not once round the Earth.
          if (d > 2 * math.pi - .4) d = 0;
          if ((left[i] || i == first) && d < way) {
            way = d;
            best = i;
          }
        }
        path.arcTo(_earth, end, way, false);
        at = best;
      }
      path.close();
    }
  }
}
