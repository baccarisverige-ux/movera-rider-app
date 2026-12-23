import 'package:flutter/widgets.dart';

/// 3B job 3 (ANSWERS 19:25, largest text at 320 wide): a fixed part of a
/// page (its title, its buttons) that may grow taller than a small phone at
/// the largest text keeps at most [share] of the screen's height and scrolls
/// inside it, only above double text. Up to double text nothing is added at
/// all: the page looks and works exactly as before.
class HeightShare extends StatelessWidget {
  const HeightShare({super.key, required this.share, required this.child});

  final double share;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Up to double text every page fits as it is: nothing is added.
    if (MediaQuery.textScalerOf(context).scale(1) <= 2) return child;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * share,
      ),
      child: SingleChildScrollView(child: child),
    );
  }
}
