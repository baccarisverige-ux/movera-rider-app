import 'package:flutter/material.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/scheduled_ride_rules.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_edit_sheets.dart';

/// Cancels [ride] at no more than the rider was [shown]. When the fee rose
/// meanwhile nothing is sent and the same question comes again with the fee
/// of now, until they agree to it or keep the ride
/// ([ReservationCancelKept]).
Future<void> cancelReservationAsShown(
  BuildContext context,
  ReservationController reservations,
  Reservation ride, {
  required ReservationCancelTerms shown,
  String? reasonId,
}) async {
  var terms = shown;
  var reason = reasonId;
  while (true) {
    try {
      await reservations.cancel(
        ride.reservationId,
        reason: reason,
        fee: terms.fee,
        shown: terms,
      );
      return;
    } on ReservationCancelFeeRose catch (rose) {
      if (!context.mounted) throw const ReservationCancelKept();
      terms = rose.terms;
      final outcome = await showCancelReservationFlow(
        context,
        reservations.byId(ride.reservationId) ?? ride,
        terms: terms,
      );
      if (!outcome.cancelled) throw const ReservationCancelKept();
      reason = outcome.reasonId ?? reason;
    }
  }
}
