import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';

// The small drawings of the approved Set pickup picture (owner 2026-12-23,
// Rules plan/pictures/set-pickup-approved-3-source.html), drawn as there.

enum SetPickupIconKind { back, search, walk, pin, next, here }

class SetPickupIcon extends StatelessWidget {
  const SetPickupIcon(this.kind, {super.key, required this.size});

  final SetPickupIconKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SetPickupIconPainter(kind),
  );
}

class _SetPickupIconPainter extends CustomPainter {
  const _SetPickupIconPainter(this.kind);

  final SetPickupIconKind kind;

  static const _ink = Color(0xFF111111);
  static const _walkBlue = Color(0xFF1B54C8);
  static const _ring = Color(0xFFA3A7AD);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / (kind == SetPickupIconKind.pin ? 32 : 24));
    Paint line([double width = 2, Color color = _ink]) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..color = color;
    Paint fill(Color color) => Paint()..color = color;
    switch (kind) {
      case SetPickupIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(19, 12)
            ..lineTo(5, 12)
            ..moveTo(11, 6)
            ..lineTo(5, 12)
            ..lineTo(11, 18),
          line(),
        );
      case SetPickupIconKind.search:
        canvas
          ..drawCircle(const Offset(11, 11), 7, line())
          ..drawLine(const Offset(16.5, 16.5), const Offset(21, 21), line());
      case SetPickupIconKind.next:
        canvas.drawPath(
          Path()
            ..moveTo(9, 5)
            ..lineTo(16, 12)
            ..lineTo(9, 19),
          line(3.4, const Color(0xFF555555)),
        );
      case SetPickupIconKind.here:
        canvas
          ..drawCircle(const Offset(12, 12), 7, line())
          ..drawCircle(const Offset(12, 12), 2.6, fill(_ink))
          ..drawCircle(const Offset(12, 12), 2.6, line());
        for (var i = 0; i < 4; i++) {
          final way = Offset.fromDirection(i * math.pi / 2);
          canvas.drawLine(
            const Offset(12, 12) + way * 7,
            const Offset(12, 12) + way * 10,
            line(),
          );
        }
      case SetPickupIconKind.walk:
        canvas.drawPath(_walkPath(), fill(_walkBlue));
      case SetPickupIconKind.pin:
        canvas
          ..drawPath(_ringPath(), line(2, _ring)..strokeJoin = StrokeJoin.miter)
          ..drawPath(_pinPath(), fill(const Color(0xFF0A0A0A)))
          ..drawCircle(const Offset(16, 11.3), 3.3, fill(Colors.white));
    }
  }

  @override
  bool shouldRepaint(_SetPickupIconPainter oldDelegate) =>
      oldDelegate.kind != kind;
}

Path _walkPath() => Path()
  ..moveTo(13.5, 5.5)
  ..cubicTo(14.6, 5.5, 15.5, 4.6, 15.5, 3.5)
  ..cubicTo(15.5, 2.4, 14.6, 1.5, 13.5, 1.5)
  ..cubicTo(12.4, 1.5, 11.5, 2.4, 11.5, 3.5)
  ..cubicTo(11.5, 4.6, 12.4, 5.5, 13.5, 5.5)
  ..close()
  ..moveTo(9.8, 8.9)
  ..lineTo(7, 23)
  ..lineTo(9.1, 23)
  ..lineTo(10.9, 15)
  ..lineTo(13, 17)
  ..lineTo(13, 23)
  ..lineTo(15, 23)
  ..lineTo(15, 15.5)
  ..lineTo(12.9, 13.5)
  ..lineTo(13.5, 10.5)
  ..cubicTo(14.8, 12, 16.8, 13, 19, 13)
  ..lineTo(19, 11)
  ..cubicTo(17.1, 11, 15.5, 10, 14.7, 8.6)
  ..lineTo(13.7, 7)
  ..cubicTo(13.3, 6.4, 12.7, 6, 12, 6)
  ..cubicTo(11.7, 6, 11.5, 6.1, 11.2, 6.1)
  ..lineTo(6, 8.3)
  ..lineTo(6, 13)
  ..lineTo(8, 13)
  ..lineTo(8, 9.6)
  ..lineTo(9.8, 8.9)
  ..close();

Path _ringPath() => Path()
  ..moveTo(10.2, 21.2)
  ..cubicTo(6.9, 21.9, 4.7, 23.2, 4.7, 24.7)
  ..cubicTo(4.7, 27, 9.8, 28.9, 16, 28.9)
  ..cubicTo(22.2, 28.9, 27.3, 27, 27.3, 24.7)
  ..cubicTo(27.3, 23.2, 25.1, 21.9, 21.8, 21.2);

Path _pinPath() => Path()
  ..moveTo(16, 2.8)
  ..cubicTo(11.1, 2.8, 7.3, 6.6, 7.3, 11.3)
  ..cubicTo(7.3, 17, 13, 21.6, 15.2, 24.2)
  ..cubicTo(15.6, 24.7, 16.4, 24.7, 16.8, 24.2)
  ..cubicTo(19, 21.6, 24.7, 17, 24.7, 11.3)
  ..cubicTo(24.7, 6.6, 20.9, 2.8, 16, 2.8)
  ..close();

/// The black label over the pin once it has dropped: "Pickup at ...".
class SetPickupLabel extends StatelessWidget {
  const SetPickupLabel({super.key, required this.text, required this.style});

  final String text;
  final TextStyle style;

  /// The room between the label's point and the pin.
  static const double overPin = 7;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        constraints: const BoxConstraints(minHeight: 26),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(7),
        ),
        child: MediaQuery.withClampedTextScaling(
          // The same words stand in the sheet at the rider's own text size.
          maxScaleFactor: 1.1,
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
      ),
      CustomPaint(size: const Size(16, 7), painter: _LabelPoint()),
    ],
  );
}

class _LabelPoint extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, -1)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -1)
      ..close(),
    Paint()..color = Colors.black,
  );

  @override
  bool shouldRepaint(_LabelPoint oldDelegate) => false;
}

/// The thin blue line over the card while the map moves. The light runs
/// along it, except with "reduce motion" and on the web, where every moving
/// thing over a moving map costs the phone its graphics memory.
class SetPickupMovingLine extends StatefulWidget {
  const SetPickupMovingLine({super.key});

  static const round = Duration(milliseconds: 1200);

  @override
  State<SetPickupMovingLine> createState() => _SetPickupMovingLineState();
}

class _SetPickupMovingLineState extends State<SetPickupMovingLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: SetPickupMovingLine.round,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kIsWeb || MediaQuery.disableAnimationsOf(context)) {
      _run
        ..stop()
        ..value = 0;
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(double.infinity, 2),
      painter: _MovingLinePainter(_run),
    ),
  );
}

class _MovingLinePainter extends CustomPainter {
  _MovingLinePainter(this.run) : super(repaint: run);

  final Animation<double> run;

  static const _light = Color(0xFF7DA2F2);
  static const _blue = Color(0xFF276EF1);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Offset.zero & size;
    canvas.drawRect(
      line,
      Paint()
        ..shader = const LinearGradient(
          colors: [_light, _blue, _blue, _light],
          stops: [0, .25, .75, 1],
          tileMode: TileMode.repeated,
        ).createShader(line.shift(Offset(size.width * run.value, 0))),
    );
  }

  @override
  bool shouldRepaint(_MovingLinePainter oldDelegate) => oldDelegate.run != run;
}

/// The way to walk on the map: a white line with short green dashes. The
/// dashes are lines of their own, so they look the same on iPhone, Android
/// and the web (the maps plugin's own dashes do not).
Set<Polyline> setPickupWalkLines(List<LatLng> way, double zoom) {
  if (way.length < 2) return const <Polyline>{};
  final meters = [
    for (var i = 1; i < way.length; i++)
      pickupSpotDistanceM(way[i - 1], way[i]),
  ];
  final total = meters.fold<double>(0, (a, b) => a + b);
  if (total <= 0) return const <Polyline>{};
  final perPoint =
      156543.03392 *
      math.cos(way.first.latitude * math.pi / 180) /
      math.pow(2, zoom);
  // At most 100 dashes, also for a long way seen from far.
  final step = math.max(_dashEvery * perPoint, total / 100);
  final dash = step * _dash / _dashEvery;

  final dashes = <List<LatLng>>[];
  for (var from = 0.0; from < total; from += step) {
    dashes.add(_piece(way, meters, from, math.min(from + dash, total)));
  }
  return {
    Polyline(
      polylineId: const PolylineId('set-pickup-walk'),
      points: way,
      width: 8,
      color: Colors.white,
      jointType: JointType.round,
      startCap: Cap.roundCap,
      endCap: Cap.roundCap,
      zIndex: 1,
    ),
    for (final (i, points) in dashes.indexed)
      Polyline(
        polylineId: PolylineId('set-pickup-walk-$i'),
        points: points,
        width: 5,
        color: const Color(0xFF28704A),
        jointType: JointType.round,
        zIndex: 2,
      ),
  };
}

const double _dash = 12;
const double _dashEvery = 17;

/// The part of [way] between two distances from its start.
List<LatLng> _piece(
  List<LatLng> way,
  List<double> meters,
  double from,
  double to,
) {
  final out = <LatLng>[];
  var start = 0.0;
  for (var i = 0; i < meters.length; i++) {
    final end = start + meters[i];
    if (meters[i] > 0 && end >= from && start <= to) {
      LatLng on(double at) {
        final t = ((at - start) / meters[i]).clamp(0.0, 1.0);
        final a = way[i], b = way[i + 1];
        return LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }

      if (out.isEmpty) out.add(on(from));
      out.add(on(to));
    }
    start = end;
  }
  return out;
}
