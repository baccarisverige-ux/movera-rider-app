import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Plan job 21: under the price of the ride, for as long as it goes on
/// after an Accept: the highest price the rider said yes to.
class LongRideAcceptedLine extends StatelessWidget {
  const LongRideAcceptedLine({super.key, required this.controller});

  final LongRideController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final answer = controller.question;
      if (answer?.state != TripLongRide.accepted) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          context.l10n.longRideAccepted(formatMoneyFull(answer!.maxPrice)),
          key: const ValueKey<String>('trip-long-ride-accepted'),
          style: waitingText(13.5, weight: FontWeight.w600),
        ),
      );
    },
  );
}
