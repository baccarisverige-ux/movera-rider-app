import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/shared/widgets/small_globe_land.dart';

/// Set pickup's satellite button (owner 2026-12-23, decisions 171 to 227): a
/// small Earth after the owner's own picture. It turns slowly all the time,
/// one round in about 26 seconds.
///
/// Light on the phone: a timer of [framesPerSecond] (not every screen frame)
/// tells only the painter, inside its own repaint boundary; nothing is
/// built again. It stands still with "reduce motion", in the background, when
/// its screen is covered, and while [still] says so.
class SmallGlobe extends StatefulWidget {
  const SmallGlobe({super.key, this.still});

  /// The Earth, and the whole picture around it (its shadow on the ground
  /// included): 766 of 1024 in the owner's picture, in its middle.
  static const double earthDiameter = 24.2 * 1.1; // decision 288
  static const double pictureSize = earthDiameter * 1024 / 766;

  /// Slow enough that a step is less than half a screen pixel.
  static const int framesPerSecond = 20;
  static const double degreesPerSecond = 14;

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
    _pictures = GlobePictures.ready;
    if (_pictures == null) unawaited(_loadPictures());
    WidgetsBinding.instance.addObserver(this);
    final now = WidgetsBinding.instance.lifecycleState;
    _awake = now == null || now == AppLifecycleState.resumed;
    widget.still?.addListener(_sync);
  }

  GlobePictures? _pictures;
  bool _failed = false;

  Future<void> _loadPictures() async {
    GlobePictures? loaded;
    try {
      loaded = await GlobePictures.load();
    } catch (error) {
      AppLog.warning('small_globe.pictures_failed', extra: {'error': '$error'});
    }
    if (!mounted) return;
    setState(() {
      _pictures = loaded;
      _failed = loaded == null;
    });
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
      size: const Size.square(SmallGlobe.pictureSize),
      painter: _pictures != null
          ? GlobePainter(_turn, _pictures!)
          : _failed
          ? SmallGlobePainter(_turn)
          : null,
    ),
  );
}

/// The three pictures of the globe (assets/images, made from the owner's
/// picture with the recipe in the Rules repo, plan/pictures/pickup-globe):
/// the sea with the ground's shadow, the land as a flat map, and the shade
/// that lies over both. Sea and shade stand still, only the land turns.
class GlobePictures {
  GlobePictures._(this.sea, this.land, this.shade);

  final ui.Image sea;
  final ui.Image land;
  final ui.Image shade;

  /// Kept for the app's life: about 0.7 MB.
  static GlobePictures? ready;
  static Future<GlobePictures>? _loading;

  static Future<GlobePictures> load() => _loading ??= _load().then(
    (all) => ready = all,
    onError: (Object error, StackTrace stack) {
      _loading = null;
      Error.throwWithStackTrace(error, stack);
    },
  );

  static Future<GlobePictures> _load() async {
    Future<ui.Image> read(String name) async {
      final data = await rootBundle.load('assets/images/globe_$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    }

    return GlobePictures._(
      await read('sea'),
      await read('land'),
      await read('shade'),
    );
  }
}

/// The sea, the turning land, the shade. The land lies on a net of the half
/// Earth that is seen; the net is made once and never changes. To turn, only
/// the flat map under it is moved sideways, so a frame is three drawings.
class GlobePainter extends CustomPainter {
  GlobePainter(this.turn, this.pictures) : super(repaint: turn);

  final ValueListenable<double> turn;
  final GlobePictures pictures;

  /// How the owner's picture looks at the Earth: over 12 east, 24 north,
  /// leaning 3 degrees.
  static const double _lng = 12;
  static const double _lat = 24;
  static const double _roll = -3;

  static const double _mapWidth = 512;
  static const double _mapHeight = 256;
  static const int _step = 10;

  static final ui.Vertices _net = _makeNet();

  /// Points on the ball of radius 1 around 0, with their place on the map.
  static ui.Vertices _makeNet() {
    const rad = math.pi / 180;
    final cp = math.cos(_lat * rad), sp = math.sin(_lat * rad);
    final cr = math.cos(_roll * rad), sr = math.sin(_roll * rad);
    const across = 360 ~/ _step + 1;
    const down = 180 ~/ _step + 1;
    final places = <Offset>[];
    final onMap = <Offset>[];
    final depth = <double>[];
    for (var row = 0; row < down; row++) {
      final lat = (90.0 - row * _step) * rad;
      for (var column = 0; column < across; column++) {
        final lng = (column * _step - 180.0) * rad;
        final x = math.cos(lat) * math.sin(lng);
        final up = math.sin(lat);
        final z = math.cos(lat) * math.cos(lng);
        final y = up * cp - z * sp;
        final near = up * sp + z * cp;
        // The map's y runs down, the ball leans.
        var place = Offset(x * cr - y * sr, -(x * sr + y * cr));
        // Just behind the edge: on the edge, so the land reaches it.
        if (near < 0) place = place / math.max(place.distance, 1e-6);
        places.add(place);
        depth.add(near);
        onMap.add(
          Offset(
            (lng / rad + _lng + 180) / 360 * _mapWidth,
            row * _step / 180 * _mapHeight,
          ),
        );
      }
    }
    final corners = <int>[];
    for (var row = 0; row + 1 < down; row++) {
      for (var column = 0; column + 1 < across; column++) {
        final a = row * across + column, b = a + 1;
        final c = a + across, d = c + 1;
        for (final three in [
          [a, b, c],
          [b, d, c],
        ]) {
          if (three.any((i) => depth[i] >= 0)) corners.addAll(three);
        }
      }
    }
    return ui.Vertices(
      ui.VertexMode.triangles,
      places,
      textureCoordinates: onMap,
      indices: corners,
    );
  }

  static final Path _ball = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: 1));
  static final Paint _picture = Paint()..filterQuality = FilterQuality.low;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    void whole(ui.Image image) => canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      frame,
      _picture,
    );
    whole(pictures.sea);
    final radius =
        size.width * SmallGlobe.earthDiameter / 2 / SmallGlobe.pictureSize;
    // The map moves east under the net: the Earth turns the other way.
    final moved = Float64List(16)
      ..[0] = _mapWidth / pictures.land.width
      ..[5] = _mapHeight / pictures.land.height
      ..[10] = 1
      ..[15] = 1
      ..[12] = turn.value % 360 / 360 * _mapWidth;
    final land = ui.ImageShader(
      pictures.land,
      TileMode.repeated,
      TileMode.clamp,
      moved,
      filterQuality: FilterQuality.low,
    );
    // Never BlendMode.dst here: without colours it aborts Impeller, the
    // drawing engine of the iPhone (TestFlight 161, 2026-12-23).
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(radius)
      ..clipPath(_ball)
      ..drawVertices(_net, BlendMode.srcOver, Paint()..shader = land)
      ..restore();
    // On the web, disposing the shader also disposes the picture it was made
    // from: the land was gone after the first frame and every later frame
    // threw. There the browser clears the shader away by itself.
    if (!kIsWeb) land.dispose();
    whole(pictures.shade);
  }

  @override
  bool shouldRepaint(GlobePainter oldDelegate) =>
      oldDelegate.turn != turn || oldDelegate.pictures != pictures;
}

/// The globe as it was until decision 226, drawn without pictures: only when
/// the pictures cannot be read. Its own numbers: 112 x 116 points, the Earth
/// 46 around 50, 50.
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
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(
        size.width * SmallGlobe.earthDiameter / SmallGlobe.pictureSize / 92,
      )
      ..translate(-50, -50)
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
