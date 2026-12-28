import 'package:flutter/material.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';

/// Rider job 7 idea 1 (mockup 2026-12-04 §1): the grey pill a price shows
/// while the server has not priced the ride yet, as wide as the price will
/// be. A soft light sweeps across it; with reduce motion on it stands
/// still. Screen readers skip it.
class PriceShimmer extends StatefulWidget {
  const PriceShimmer({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius,
    this.color = base,
    this.light = highlight,
  });

  final double width;
  final double height;

  /// The corners; a pill (half the height) when null. D-4a: the Confirming
  /// row's square.
  final BorderRadius? borderRadius;

  /// The pill and the light that sweeps over it.
  final Color color;
  final Color light;

  static const Color base = Color(0xFFE7EBEE);
  static const Color highlight = Color(0xFFF4F6F7);
  static const Duration period = Duration(milliseconds: 1200);

  @override
  State<PriceShimmer> createState() => _PriceShimmerState();
}

class _PriceShimmerState extends State<PriceShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: PriceShimmer.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MoveraMotion.reduced(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius =
        widget.borderRadius ?? BorderRadius.circular(widget.height / 2);
    return ExcludeSemantics(
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _sweep,
          builder: (context, _) {
            final x = _sweep.value * 3 - 1.5;
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment(x - 1, 0),
                  end: Alignment(x + 1, 0),
                  colors: [widget.color, widget.light, widget.color],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
