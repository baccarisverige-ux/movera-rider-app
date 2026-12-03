import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_core.dart';

/// Painters of the two driving games, drawn like the mockup
/// (plan/screens-2026-12-03-games/mockup/games.html) in its 334 x 300 world,
/// scaled to the card. Each repaints from its engine only (no setState).
const _grass = Color(0xFF1D6B3A);
const _road = Color(0xFF2B2F36);
const _coin = Color(0xFFF5C542);
const _coinInk = Color(0xFFD99A18);

void _rr(Canvas c, Rect r, double rad, Paint p) =>
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rad)), p);

/// The approved simple white car ("Keep first one"): white rounded body,
/// dark square window; other colours for the traffic.
void paintCar(
  Canvas c,
  double x,
  double y,
  double ang, {
  Color color = Colors.white,
  double w = 30,
  double l = 50,
}) {
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  _rr(
    c,
    Rect.fromLTWH(-w / 2 + 3, -l / 2 + 4, w, l),
    9,
    Paint()..color = const Color(0x47000000),
  );
  _rr(c, Rect.fromLTWH(-w / 2, -l / 2, w, l), 9, Paint()..color = color);
  _rr(
    c,
    Rect.fromLTWH(-w * 0.3, -l * 0.2, w * 0.6, w * 0.6),
    3,
    Paint()
      ..color = color == Colors.white
          ? const Color(0xFF1B2530)
          : const Color(0x73000000),
  );
  c.restore();
}

final _mPainter = TextPainter(
  text: const TextSpan(
    text: 'M',
    style: TextStyle(
      color: _coinInk,
      fontSize: 11,
      fontWeight: FontWeight.w700,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();

void paintCoin(Canvas c, double x, double y, double sx) {
  c.save();
  c.translate(x, y);
  c.scale(sx.abs().clamp(0.15, 1.3), 1);
  c.drawCircle(Offset.zero, 9, Paint()..color = _coin);
  _mPainter.paint(c, Offset(-_mPainter.width / 2, -_mPainter.height / 2 + 1));
  c.restore();
}

abstract class _WorldPainter extends CustomPainter {
  _WorldPainter(Listenable repaint) : super(repaint: repaint);

  void paintWorld(Canvas c);

  Color get backdrop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Fit the width; the world's edge colour fills above and below.
    canvas.drawRect(Offset.zero & size, Paint()..color = backdrop);
    final k = math.min(size.width / kWorldW, size.height / kWorldH);
    canvas.translate(
      (size.width - kWorldW * k) / 2,
      (size.height - kWorldH * k) / 2,
    );
    canvas.scale(k);
    paintWorld(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FilbytePainter extends _WorldPainter {
  FilbytePainter(this.e) : super(e);
  final FilbyteEngine e;

  @override
  Color get backdrop => _grass;

  @override
  void paintWorld(Canvas c) {
    c.drawRect(
      const Rect.fromLTWH(0, 0, kWorldW, kWorldH),
      Paint()..color = _grass,
    );
    c.drawRect(
      const Rect.fromLTWH(kWorldW / 2 - 135, -200, 270, kWorldH + 400),
      Paint()..color = _road,
    );
    final white = Paint()..color = Colors.white;
    for (final x in const [kWorldW / 2 - 45, kWorldW / 2 + 45]) {
      for (var y = -200 + e.roadOffset; y < kWorldH + 200; y += 40) {
        c.drawRect(Rect.fromLTWH(x - 2, y, 4, 20), white);
      }
    }
    final edge = Paint()..color = const Color(0xFFE9E9E9);
    c.drawRect(
      const Rect.fromLTWH(kWorldW / 2 - 135, -200, 4, kWorldH + 400),
      edge,
    );
    c.drawRect(
      const Rect.fromLTWH(kWorldW / 2 + 131, -200, 4, kWorldH + 400),
      edge,
    );
    for (final coin in e.coinList) {
      final x = FilbyteEngine.lanesX[coin.lane];
      if (coin.taken) {
        final k = ((e.t - coin.takenAt) / 0.35).clamp(0.0, 1.0);
        c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - k));
        paintCoin(c, x, FilbyteEngine.carY - 30 * k, 1.3);
        c.restore();
      } else if (coin.y > -110) {
        paintCoin(c, x, coin.y, math.cos(e.t * 6 + coin.y / 40));
      }
    }
    for (final o in e.obstacles) {
      paintCar(
        c,
        FilbyteEngine.lanesX[o.lane],
        o.y,
        math.pi,
        color: Color(o.color),
      );
    }
    paintCar(c, e.carX, FilbyteEngine.carY, e.tilt);
  }
}

class PickupPainter extends _WorldPainter {
  PickupPainter(this.e) : super(e);
  final PickupEngine e;

  @override
  Color get backdrop => const Color(0xFF6C737D);

  static const _blocks = <(double, double, double, double, int)>[
    (0, 0, 25, 230, 0xFFBFE3C2),
    (65, 0, 82, 98, 0xFFC9CED6),
    (65, 112, 82, 118, 0xFFC9CED6),
    (187, 0, 83, 130, 0xFFBFE3C2),
    (187, 170, 83, 60, 0xFFC9CED6),
    (0, 270, 334, 30, 0xFFC9CED6),
    (310, 0, 24, 270, 0xFFC9CED6),
    (187, 232, 83, 18, 0xFFC9CED6),
  ];

  @override
  void paintWorld(Canvas c) {
    c.drawRect(
      const Rect.fromLTWH(0, 0, kWorldW, kWorldH),
      Paint()..color = const Color(0xFF6C737D),
    );
    for (final (x, y, w, h, col) in _blocks) {
      _rr(
        c,
        Rect.fromLTWH(x + 3, y + 3, w - 6, h - 6),
        8,
        Paint()..color = Color(col),
      );
    }
    _rr(
      c,
      const Rect.fromLTWH(90, 20, 40, 30),
      6,
      Paint()..color = const Color(0xFF9FB4D8),
    );
    final dash = Paint()
      ..color = const Color(0x80FFFFFF)
      ..strokeWidth = 2;
    for (final y in const [58.0, 150.0, 250.0]) {
      for (var x = 0.0; x < kWorldW; x += 20) {
        c.drawLine(Offset(x, y), Offset(x + 10, y), dash);
      }
    }
    for (final x in const [45.0, 167.0, 290.0]) {
      for (var y = 0.0; y < 270; y += 20) {
        c.drawLine(Offset(x, y), Offset(x, y + 10), dash);
      }
    }
    final (cx, cy, ang) = e.pose;
    final path = Path()..moveTo(cx, cy);
    var acc = 0.0;
    for (var i = 1; i < PickupEngine.route.length; i++) {
      acc += PickupEngine.route[i].distanceTo(PickupEngine.route[i - 1]);
      if (acc > e.s) {
        path.lineTo(PickupEngine.route[i].x, PickupEngine.route[i].y);
      }
    }
    c.drawPath(
      path,
      Paint()
        ..color = const Color(0xCC4F8FF0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final bob = math.sin(e.t * 5) * 3;
    final pin = Path()
      ..addArc(
        Rect.fromCircle(center: Offset(290, 62 + bob), radius: 13),
        math.pi * 0.85,
        math.pi * 1.3,
      )
      ..lineTo(290, 82 + bob)
      ..close();
    c.drawPath(pin, Paint()..color = const Color(0xFF1F5FBF));
    c.drawCircle(Offset(290, 61 + bob), 5, Paint()..color = Colors.white);
    paintCar(c, cx, cy, ang, w: 22, l: 36);
    if (e.waitingForTurn) {
      final arrow = Paint()
        ..color = Colors.white
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final d = e.nextTurn.toDouble();
      c.drawLine(
        Offset(kWorldW / 2 - 14 * d, kWorldH - 60),
        Offset(kWorldW / 2 + 14 * d, kWorldH - 60),
        arrow,
      );
      c.drawLine(
        Offset(kWorldW / 2 + 14 * d, kWorldH - 60),
        Offset(kWorldW / 2 + 6 * d, kWorldH - 66),
        arrow,
      );
      c.drawLine(
        Offset(kWorldW / 2 + 14 * d, kWorldH - 60),
        Offset(kWorldW / 2 + 6 * d, kWorldH - 54),
        arrow,
      );
    }
    final tl = e.secondsLeft;
    c.drawRect(
      const Rect.fromLTWH(12, 42, 150, 8),
      Paint()..color = const Color(0x59000000),
    );
    c.drawRect(
      Rect.fromLTWH(12, 42, 150 * tl / PickupEngine.limitSeconds, 8),
      Paint()
        ..color = tl < 4 ? const Color(0xFFE2574C) : const Color(0xFF3ECF6E),
    );
  }
}
