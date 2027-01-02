import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';

/// The line marks of the pictures, drawn on a 24 x 24 field.
class _Mark extends CustomPainter {
  const _Mark(this.shape, this.color, this.width);

  final Path Function() shape;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      shape(),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.shape != shape || old.color != color || old.width != width;
}

Path _right() => Path()
  ..moveTo(9, 5)
  ..lineTo(16, 12)
  ..lineTo(9, 19);

Path _back() => Path()
  ..moveTo(15, 4)
  ..lineTo(7, 12)
  ..lineTo(15, 20);

/// The arrow with a line, of the support chat (chat-2).
Path _backArrow() => Path()
  ..moveTo(20.5, 12)
  ..lineTo(4, 12)
  ..moveTo(10.5, 5.5)
  ..lineTo(4, 12)
  ..lineTo(10.5, 18.5);

Path _down() => Path()
  ..moveTo(5, 9)
  ..lineTo(12, 16)
  ..lineTo(19, 9);

Path _search() => Path()
  ..addOval(Rect.fromCircle(center: const Offset(10.5, 10.5), radius: 7.5))
  ..moveTo(16.2, 16.2)
  ..lineTo(21, 21);

/// The black arrow at the end of a row.
class RiderChevron extends StatelessWidget {
  const RiderChevron({
    super.key,
    this.size = 50 / 3,
    this.color,
    this.width = 2.1,
  });

  final double size;
  final Color? color;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Mark(_right, color ?? RiderLook.ink, width),
  );
}

/// The small arrow down after words that open a choice.
class RiderDownMark extends StatelessWidget {
  const RiderDownMark({super.key, this.size = 12, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Mark(_down, color ?? RiderLook.ink, 2.6),
  );
}

/// The back arrow of a page; put it in the page's own back button.
class RiderBackMark extends StatelessWidget {
  const RiderBackMark({
    super.key,
    this.size = 22,
    this.color,
    this.arrow = false,
  });

  /// With a line behind it.
  final bool arrow;

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Mark(arrow ? _backArrow : _back, color ?? RiderLook.ink, 2.1),
  );
}

class RiderSearchMark extends StatelessWidget {
  const RiderSearchMark({super.key, this.size = 68 / 3, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Mark(_search, color ?? RiderLook.ink, 2.3),
  );
}

/// The light blue pill with blue words ("Previously used").
class RiderBluePill extends StatelessWidget {
  const RiderBluePill(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: RiderLook.blueFill,
      shape: StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        label,
        style: moveraFont(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          letterSpacing: -.1,
          color: RiderLook.blueText,
        ),
      ),
    ),
  );
}

/// The handle at the top of a sheet.
class RiderSheetHandle extends StatelessWidget {
  const RiderSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: ShapeDecoration(
      color: RiderLook.handle,
      shape: StadiumBorder(),
    ),
    child: SizedBox(width: 134 / 3, height: 4),
  );
}
