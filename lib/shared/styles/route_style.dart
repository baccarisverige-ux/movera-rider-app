import 'package:flutter/material.dart';

/// Shared map-route appearance for every Rider map.
///
/// The route runs from the green pickup to the blue destination, the same
/// colours as the pickup and destination icons in "Where to?", with a thin
/// white casing so it reads on any map.
abstract final class RiderRouteStyle {
  static const Color pickup = Color(0xFF079A60);
  static const Color destination = Color(0xFF1769E8);
  static const Color casing = Colors.white;

  /// Kept for callers that need one colour (e.g. a fallback line).
  static const Color color = Color(0xFF0F82A4);

  /// The route colour at [t] (0 = pickup, 1 = destination).
  static Color at(double t) => Color.lerp(pickup, destination, t.clamp(0, 1))!;

  /// CHOOSE-RIDE-REDESIGN R-5: the colour the line ends in on Choose your
  /// ride only (every other map keeps [destination]).
  static const Color chooseRideEnd = Color(0xFF111111);

  /// Choose your ride's route colour at [t] (0 = pickup, 1 = its end).
  static Color chooseRideAt(double t) =>
      Color.lerp(pickup, chooseRideEnd, t.clamp(0, 1))!;

  /// v0.18.169 (contract.json#riderTripRouteLine): the Movera colours of
  /// the Finding driver trip line, never blue: the dark edge and the green
  /// line on it.
  static const Color moveraInk = Color(0xFF12201C);
  static const Color moveraGreen = Color(0xFF2FBF5B);

  /// The Finding driver line is one green along its whole length.
  static Color moveraAt(double t) => moveraGreen;
}
