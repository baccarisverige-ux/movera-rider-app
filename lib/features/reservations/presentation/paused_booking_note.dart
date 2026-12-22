import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Whether the server refuses to cancel a booked ride in [status]: the
/// rider is blocked and the driver is not on the way yet.
bool bookedCancelRefused(ReservationStatus status) =>
    RiderModeration.noRideChanges && !status.isDriverOnTheWay;

/// In the place of Cancel while [bookedCancelRefused]: why, and support.
class PausedBookingNote extends StatelessWidget {
  const PausedBookingNote({super.key});

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('reservation-paused-note'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        // Row L-SUPPORT-RIDER-SMALL: a banned account is not "paused".
        RiderModeration.current.value.level == ModerationLevel.banned
            ? context.l10n.resBlockedCancel
            : context.l10n.resPausedCancel,
        style: reservationText(14, color: kReservationMuted, height: 1.35),
      ),
      const SizedBox(height: 12),
      ReservationGhostButton(
        label: context.l10n.accountStatusContactSupport,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const SupportMessages(canWrite: true),
          ),
        ),
      ),
    ],
  );
}
