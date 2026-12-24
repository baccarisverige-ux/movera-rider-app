import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Payment screens D-6 / D-2 (owner pictures Bs, 1a, 3a, 9b, 2026-12-15):
/// the green cash note of "Pay in car", drawn in code (our own icon, not a
/// brand mark). One widget for the Set location pay row, the Payment sheet
/// and the Payments tab.
class PayInCarIcon extends StatelessWidget {
  const PayInCarIcon({super.key, this.size = 30, this.tile = true});

  /// Owner 2026-12-24 (rider look): the green note as a sticker, everywhere.
  /// false draws the old plain green note (kept, not used).
  final bool tile;

  /// The square the icon sits in (the 30 x 30 logo tiles of the pictures).
  final double size;

  /// The note's green.
  static const Color green = Color(0xFF15803D);

  @override
  Widget build(BuildContext context) => tile
      ? SizedBox.square(
          dimension: size,
          // The sticker has air of its own around it: drawn a little larger,
          // the note is as wide as the room it stands in.
          child: OverflowBox(
            maxWidth: size * 1.2,
            maxHeight: size * 1.2,
            child: RiderStickerIcon(RiderSticker.cash, size: size * 1.2),
          ),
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
