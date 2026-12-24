part of 'select_ride.dart';

/// Rider look (owner 2026-12-24): the white card with a thin grey line under a
/// ride's words. It lies
/// under the row and is not a part of its size, so no row is higher, no stop
/// moves and the push counts as before.
///
/// The rows' boxes touch each other; the cards leave [_apart] free at the top
/// and at the bottom. In the push the boxes come over each other until the
/// words nearly touch: the two cards then give way by as much, each up to its
/// own words, so no card ever lies over the words of the next.
class _RowGround extends CustomPainter {
  _RowGround({required this.item, required this.moves}) : super(repaint: moves);

  final int item;
  final ValueListenable<({int? into, Map<int, double> moves})> moves;

  static const double _apart = 3.5;

  /// The least room left between a card's edge and its box: up to the words.
  static const double _most = 15;

  @override
  void paint(Canvas canvas, Size size) {
    final drawn = moves.value.moves;
    double at(int i) => drawn[i] ?? 0;
    double inset(double over) =>
        (_apart + math.max(0, over) / 2).clamp(_apart, _most);
    final top = item == 0 ? _apart : inset(at(item - 1) - at(item));
    final bottom = inset(at(item) - at(item + 1));
    if (size.height <= top + bottom) return;
    final card = RRect.fromLTRBR(
      0,
      top,
      size.width,
      size.height - bottom,
      const Radius.circular(_v38Radius),
    );
    canvas
      ..drawRRect(card, Paint()..color = Colors.white)
      ..drawRRect(
        card.deflate(.5),
        Paint()
          ..color = RiderLook.cardFrame
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
  }

  @override
  bool shouldRepaint(_RowGround old) => old.item != item || old.moves != moves;
}

/// The small person before the seats: blue with a black outline (rider look).
/// It takes the room of the icon it replaces and stands on the same line.
class _SeatPerson extends CustomPainter {
  const _SeatPerson();

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24 x 24 field; its feet end at 22.1.
    final unit = size.width / 22;
    canvas
      ..translate(
        size.width / 2 - 12 * unit,
        size.height * (1 - _seatIconInkFoot) - 22.1 * unit,
      )
      ..scale(unit);
    final body = Path()
      ..moveTo(3.5, 21)
      ..cubicTo(3.5, 16, 7, 13.5, 12, 13.5)
      ..cubicTo(17, 13.5, 20.5, 16, 20.5, 21)
      ..close();
    final fill = Paint()..color = RiderLook.blue;
    final line = Paint()
      ..color = RiderLook.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    for (final paint in [fill, line]) {
      canvas
        ..drawCircle(const Offset(12, 7.5), 4.5, paint)
        ..drawPath(body, paint);
    }
  }

  @override
  bool shouldRepaint(_SeatPerson old) => false;
}

/// CHOOSE-RIDE-REDESIGN 4: the pill and a 6 pt gap after it; the gap
/// closes with the pill (never wider than what is left of it), so the
/// description slides all the way into the pill's place.
class _BadgeGap extends SingleChildRenderObjectWidget {
  const _BadgeGap({required super.child});

  static const double gap = 6;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBadgeGap();
}

class _RenderBadgeGap extends RenderProxyBox {
  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    final width = child.size.width;
    size = constraints.constrain(
      Size(width + math.min(_BadgeGap.gap, width), child.size.height),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final w = child?.getMinIntrinsicWidth(height) ?? 0;
    return w + math.min(_BadgeGap.gap, w);
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final w = child?.getMaxIntrinsicWidth(height) ?? 0;
    return w + math.min(_BadgeGap.gap, w);
  }
}
