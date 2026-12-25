import 'package:flutter/widgets.dart';

/// The map a little higher than its place ([more] points up). Only painted
/// there: what it follows is told while the page is laid out, when nothing
/// may be built again.
class MapMoreLift extends StatelessWidget {
  const MapMoreLift({
    super.key,
    required this.follows,
    required this.more,
    required this.child,
  });

  final Listenable follows;
  final double Function() more;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flow(
    delegate: _Lift(follows, more),
    clipBehavior: Clip.none,
    children: [child],
  );
}

class _Lift extends FlowDelegate {
  _Lift(this.follows, this.more) : super(repaint: follows);

  final Listenable follows;
  final double Function() more;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      constraints;

  @override
  void paintChildren(FlowPaintingContext context) => context.paintChild(
    0,
    transform: Matrix4.translationValues(0, -more(), 0),
  );

  @override
  bool shouldRepaint(_Lift old) => true;
}
