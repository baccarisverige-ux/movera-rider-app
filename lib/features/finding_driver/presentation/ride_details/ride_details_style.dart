import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

/// c4 Ride details (approved mock-up 2026-12-18, c4-ridedetails-en/sv.png):
/// the sizes and text styles of the sheet in one place; the colours are the
/// rider look's (2026-12-24, ov-trip.png).
abstract final class RideDetailsStyle {
  static const Color ink = RiderLook.ink;
  static const Color label = RiderTripLook.muted;
  static const Color hairline = Color(0xFFE1E5EB);
  static const Color cancelFill = RiderLook.card;
  static const Color cancelText = RiderTripLook.red;

  /// Receipt rows and buttons.
  static const double rowHeight = 48;
  static const double buttonHeight = 48;
  static const double buttonRadius = 24;
  static const double buttonGap = 10;

  /// The hairline between two route points (c3 + 14 px).
  static const double routeLine = 30;

  static TextStyle title() =>
      moveraFont(fontSize: 17, fontWeight: FontWeight.w600, color: ink);
  static TextStyle value() =>
      moveraFont(fontSize: 15, fontWeight: FontWeight.w500, color: ink);
  static TextStyle labelText() =>
      moveraFont(fontSize: 13, fontWeight: FontWeight.w400, color: label);
  static TextStyle link() =>
      moveraFont(fontSize: 13, fontWeight: FontWeight.w500, color: ink);

  /// Words that open something: Edit, Add stop.
  static TextStyle action() => moveraFont(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: RiderLook.blueText,
  );
  static TextStyle button(Color color) =>
      moveraFont(fontSize: 15, fontWeight: FontWeight.w600, color: color);
}
