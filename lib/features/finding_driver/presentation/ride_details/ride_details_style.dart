import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// c4 Ride details (approved mock-up 2026-12-18, c4-ridedetails-en/sv.png):
/// the colours, sizes and text styles of the sheet in one place.
abstract final class RideDetailsStyle {
  static const Color ink = Color(0xFF111111);
  static const Color label = Color(0xFF8A8F94);
  static const Color hairline = Color(0xFFEDEDED);
  static const Color cancelFill = Color(0xFFF1F1F1);
  static const Color cancelText = Color(0xFFC62828);

  /// Receipt rows and buttons.
  static const double rowHeight = 48;
  static const double buttonHeight = 48;
  static const double buttonRadius = 12;
  static const double buttonGap = 10;

  /// The hairline between two route points (c3 + 14 px).
  static const double routeLine = 30;

  static TextStyle title() => GoogleFonts.poppins(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: ink,
  );
  static TextStyle value() => GoogleFonts.poppins(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: ink,
  );
  static TextStyle labelText() => GoogleFonts.poppins(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: label,
  );
  static TextStyle link() => GoogleFonts.poppins(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: ink,
  );
  static TextStyle button(Color color) => GoogleFonts.poppins(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: color,
  );
}
