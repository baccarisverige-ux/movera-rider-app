import 'package:flutter/material.dart';

/// Payment screens D-6 / D-2 (owner pictures Bs, 1a, 3a, 9b, 2026-12-15):
/// the green cash note of "Pay in car", drawn in code (our own icon, not a
/// brand mark). One widget for the Set location pay row, the Payment sheet
/// and the Payments tab.
class PayInCarIcon extends StatelessWidget {
  const PayInCarIcon({super.key, this.size = 30, this.tile = false});

  /// Owner 2026-12-21 (payment-approved.png): in the payment lists the note
  /// sits on a light green rounded tile, dark green ink. The other places
  /// (Choose a ride, Set location) keep the plain green note.
  final bool tile;

  static const Color tileFill = Color(0xFFD3F0B4);
  static const Color tileInk = Color(0xFF16541A);

  /// The square the icon sits in (the 30 x 30 logo tiles of the pictures).
  final double size;

  /// The note's green.
  static const Color green = Color(0xFF15803D);

  @override
  Widget build(BuildContext context) => tile
      ? Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tileFill,
            borderRadius: BorderRadius.circular(size * 0.25),
          ),
          child: const CustomPaint(painter: _TileNotePainter()),
        )
      : SizedBox.square(
          dimension: size,
          child: const CustomPaint(painter: _CashNotePainter()),
        );
}

class _CashNotePainter extends CustomPainter {
  const _CashNotePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.085;
    final ink = Paint()
      ..color = PayInCarIcon.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = PayInCarIcon.green;
    // The note: about 9:5, centred, slightly rounded corners.
    final w = s * 0.9;
    final h = s * 0.5;
    final note = Rect.fromCenter(
      center: Offset(s / 2, s / 2),
      width: w - stroke,
      height: h - stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(note, Radius.circular(s * 0.04)),
      ink,
    );
    // The middle disc (an oval, as on the pictures) and the two dots.
    canvas.drawOval(
      Rect.fromCenter(center: note.center, width: h * 0.42, height: h * 0.52),
      ink,
    );
    final dot = s * 0.05;
    canvas
      ..drawCircle(Offset(note.left + w * 0.2, note.center.dy), dot, fill)
      ..drawCircle(Offset(note.right - w * 0.2, note.center.dy), dot, fill);
  }

  @override
  bool shouldRepaint(_CashNotePainter oldDelegate) => false;
}

/// The banknote on the tile: filled dark green note, a thin light inner
/// frame, a light coin in the centre and two small light dots.
class _TileNotePainter extends CustomPainter {
  const _TileNotePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final note = Rect.fromCenter(center: c, width: s * 0.66, height: s * 0.4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(note, Radius.circular(s * 0.05)),
      Paint()..color = PayInCarIcon.tileInk,
    );
    final light = Paint()..color = PayInCarIcon.tileFill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        note.deflate(s * 0.055),
        Radius.circular(s * 0.025),
      ),
      Paint()
        ..color = PayInCarIcon.tileFill
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.03,
    );
    canvas
      ..drawCircle(c, s * 0.075, light)
      ..drawCircle(Offset(note.left + note.width * 0.22, c.dy), s * 0.03, light)
      ..drawCircle(
        Offset(note.right - note.width * 0.22, c.dy),
        s * 0.03,
        light,
      );
  }

  @override
  bool shouldRepaint(_TileNotePainter oldDelegate) => false;
}
