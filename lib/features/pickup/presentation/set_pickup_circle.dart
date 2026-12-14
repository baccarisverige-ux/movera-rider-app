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
          strokeWidth: 2,
          strokeColor: const Color(0xFF2D5878).withValues(alpha: 0.55),
          fillColor: const Color(0xFF2D5878).withValues(alpha: 0.08),
        ),
      };
