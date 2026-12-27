import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The words on a ride's card.
TextStyle rideCardText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = RiderLook.ink,
  double? height,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: 0,
);

/// The app's large text.
bool rideCardLarge(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) >= 1.6;

/// The very light grey card with its thin line (owner 2026-12-27).
final rideCardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(RiderLook.cardRadius),
  side: const BorderSide(color: RiderLook.clearBoxLine, width: .7),
);

/// The ride's car, on white.
class RideCardCar extends StatelessWidget {
  const RideCardCar({super.key, required this.asset, this.pictureKey});

  final String asset;
  final Key? pictureKey;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 54,
    height: 36,
    child: Image.asset(
      asset,
      key: pictureKey,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const Icon(
        Icons.directions_car_filled_rounded,
        color: RiderLook.muted,
      ),
    ),
  );
}

/// What happened to the ride ("Completed", "Ended early", "Cancelled ·
/// fee 50 kr"), or whether a booked ride has its driver.
class RideStatusPill extends StatelessWidget {
  const RideStatusPill({super.key, required this.ride});

  final Reservation ride;

  static const _green = (Color(0xFFDDF3E4), Color(0xFF256B41));
  static const _red = (Color(0xFFFCE4E1), Color(0xFFA32A1E));
  static const _blue = (RiderLook.blueFill, Color(0xFF1B65C5));
  static const _plain = (RiderLook.card, RiderLook.heading);

  @override
  Widget build(BuildContext context) {
    final status = ReservationFormat.historyStatus(ride);
    final (fill, words) = status == null
        ? (ride.driverAssigned ? _blue : _plain)
        : ride.paymentFailed
        ? _red
        : ride.status == ReservationStatus.completed && !ride.endedEarly
        ? _green
        : _plain;
    return Container(
      key: status == null ? null : const ValueKey('history-status-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status ?? ReservationFormat.driverBadge(ride),
        style: rideCardText(11.5, weight: FontWeight.w600, color: words),
      ),
    );
  }
}

/// The car, the ride's name and its price. With large text the price stands
/// under the name.
class RideCardHead extends StatelessWidget {
  const RideCardHead({
    super.key,
    required this.car,
    required this.name,
    required this.price,
  });

  final Widget car;
  final String name;
  final String price;

  @override
  Widget build(BuildContext context) {
    final large = rideCardLarge(context);
    final title = Text(name, style: rideCardText(15, weight: FontWeight.w700));
    final sum = Text(price, style: rideCardText(14, weight: FontWeight.w600));
    return Row(
      children: [
        car,
        const SizedBox(width: 10),
        Expanded(
          child: large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, sum],
                )
              : title,
        ),
        if (!large) sum,
      ],
    );
  }
}
