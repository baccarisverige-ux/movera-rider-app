import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Why a blocked rider cannot change a booked ride, and support. Not in the
/// place of Cancel since contract 0.18.246 limitedSession.bookedRide (server
/// #475): a blocked rider may cancel an own booked ride that has not started.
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
