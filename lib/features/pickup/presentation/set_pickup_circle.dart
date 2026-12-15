import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// PICKUP-CIRCLE-300 (owner order 2026-12-14; contract.json#pickupLock.circle):
/// Set pickup shows a circle of the quote's radius (Quote.pickupLockMeters)
/// around the point the shown price was quoted for. Inside it a pin move
/// asks no new price and no address (no Google call); outside it the pin
/// is looked up and priced again as before.

/// Straight-line (haversine) distance in metres, R = 6371008.8 m, as the
/// server measures the circle at booking.
double setPickupCircleMeters(LatLng a, LatLng b) {
  const r = 6371008.8;
  double rad(double d) => d * math.pi / 180;
  final dp = rad(b.latitude - a.latitude);
  final dl = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dp / 2), 2) +
      math.cos(rad(a.latitude)) *
          math.cos(rad(b.latitude)) *
          math.pow(math.sin(dl / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// [pin] lies inside the circle of [meters] around [centre] (0 = off).
bool insideSetPickupCircle(LatLng centre, int meters, LatLng pin) =>
    meters > 0 && setPickupCircleMeters(centre, pin) <= meters;

/// The visible circle on the Set pickup map; none when the radius is 0.
Set<Circle> setPickupCircles(LatLng centre, int meters) => meters <= 0
    ? const <Circle>{}
    : {
        Circle(
          circleId: const CircleId('set-pickup-circle'),
          center: centre,
          radius: meters.toDouble(),
          // Owner 2026-12-14 ("simple, classy"): thin and quiet.
          strokeWidth: 1,
          strokeColor: const Color(0xFF11181D).withValues(alpha: 0.35),
          fillColor: const Color(0xFF11181D).withValues(alpha: 0.04),
        ),
      };

/// PICKUP-CIRCLE-300 (owner FINAL 2026-12-14: "you write calculation with
/// 3 point, like moving the 3 points like it's loading"): the Confirm label
/// while the new price is worked out: "Calculating" and three dots that
/// light up one after the other, over and over.
class SetPickupCalculating extends StatefulWidget {
  const SetPickupCalculating({
    super.key,
    required this.label,
    required this.style,
  });

  final String label;
  final TextStyle style;

  /// One round of the three dots.
  static const round = Duration(milliseconds: 1200);

  @override
  State<SetPickupCalculating> createState() => _SetPickupCalculatingState();
}

class _SetPickupCalculatingState extends State<SetPickupCalculating>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: SetPickupCalculating.round,
  )..repeat();

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }

  /// Dot [i] is brightest a third of a round after dot i - 1: a wave.
  double _opacity(int i) {
    final t = (_dots.value - i / 3) % 1.0;
    return 0.25 + 0.75 * (0.5 + 0.5 * math.cos(2 * math.pi * t));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          key: const ValueKey('set-pickup-confirm-label'),
          maxLines: 1,
          style: widget.style,
        ),
        AnimatedBuilder(
          animation: _dots,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Opacity(
                  key: ValueKey('set-pickup-calc-dot-$i'),
                  opacity: _opacity(i),
                  child: Text('.', style: widget.style),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
