import 'package:flutter/material.dart';

/// L-BUTTON-HEIGHT-54: a button's old fixed height becomes its smallest
/// height, so a label that needs more (large text) makes the button taller
/// instead of being cut. Where the label fits, the button keeps exactly its
/// old size and touch area: Material buttons inside do not add their 48 pt
/// touch padding (a fixed SizedBox forced that away before too).
class ButtonMinHeight extends StatelessWidget {
  const ButtonMinHeight({
    super.key,
    required this.height,
    this.width,
    required this.child,
  });

  /// The old fixed height, now the smallest.
  final double height;

  /// The old width, unchanged (null: none was set).
  final double? width;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final w = width;
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: height,
        minWidth: w ?? 0,
        maxWidth: w == null || w == double.infinity ? double.infinity : w,
      ),
      child: Theme(
        data: Theme.of(
          context,
        ).copyWith(materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
        child: child,
      ),
    );
  }
}
