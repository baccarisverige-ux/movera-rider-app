import 'package:flutter/material.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The colours of the booked-ride pages in the look the owner approved on
/// 2026-12-24. The other pages that use [reservationText] keep theirs.
const Color kBookedMuted = Color(0xFF5C656C);

TextStyle bookedText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = RiderLook.ink,
  double? height,
  double? letterSpacing,
}) => reservationText(
  size,
  weight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// The blue of the top behind a page that lays its own space under the
/// status bar.
class BookedPage extends StatelessWidget {
  const BookedPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    // The list ends under the top row, so nothing scrolls up to the clock.
    body: RiderBlueTop(coverStatusBar: false, child: child),
  );
}
