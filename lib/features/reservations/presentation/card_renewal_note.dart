import 'package:flutter/material.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// Decision 122 (contract 0.18.252 `cardPayments.renewalRefused.texts`):
/// on a booked card ride whose new hold was refused, what happened and
/// what the rider can do, per `cardRenewal.state`.
class CardRenewalNote extends StatelessWidget {
  const CardRenewalNote({
    super.key,
    required this.renewal,
    this.timeZone,
    this.payInCarOffered,
    this.onChange,
    this.onConfirm,
  });

  /// The ride's `cardRenewal` (booked ride page and live ride page alike).
  final CardRenewal renewal;

  /// The pickup zone's IANA time zone; null = the device's.
  final String? timeZone;

  /// Row L-RENEWAL-NOTE-NO-CASH-ZONE: true when the ride's zone offers pay in
  /// the car. Otherwise (no pay in the car, or not known) the server never
  /// moves the ride (contract renewalRefused.noPayInCar), so the refused
  /// body ("Otherwise you pay in the car") is not shown; the title and the
  /// choice of another card stay. The contract has no other body text.
  final bool? payInCarOffered;

  /// refused: another card or wallet (the payment choice of the ride).
  final VoidCallback? onChange;

  /// confirm_needed: the same card again (`cardPayments.holdReconfirm`).
  final VoidCallback? onConfirm;

  /// `payInCarAt` in the ride's zone time, with the day when not today.
  static String timeOf(String? timeZone, DateTime at, {DateTime? now}) {
    final wall = zoneWallTime(at, timeZone);
    final clock = now ?? DateTime.now();
    final today =
        wall.year == clock.year &&
        wall.month == clock.month &&
        wall.day == clock.day;
    final time = ReservationFormat.time(wall);
    return today ? time : '${ReservationFormat.cardDate(wall)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final at = renewal.payInCarAt;
    final time = at == null ? null : timeOf(timeZone, at);
    final (
      String? title,
      String? body,
      String? button,
      Key? key,
      onTap,
    ) = switch (renewal.state) {
      CardRenewal.refused when time != null && payInCarOffered == true => (
        l10n.cardRenewalRefusedTitle,
        l10n.cardRenewalRefusedBody(time),
        l10n.declinedChange,
        const ValueKey('card-renewal-change'),
        onChange,
      ),
      CardRenewal.refused => (
        l10n.cardRenewalRefusedTitle,
        null,
        l10n.declinedChange,
        const ValueKey('card-renewal-change'),
        onChange,
      ),
      CardRenewal.confirmNeeded when time != null => (
        null,
        l10n.cardRenewalConfirmLine(time),
        l10n.cardRenewalConfirmButton,
        const ValueKey('card-renewal-confirm'),
        onConfirm,
      ),
      CardRenewal.confirmNeeded => (
        null,
        null,
        l10n.cardRenewalConfirmButton,
        const ValueKey('card-renewal-confirm'),
        onConfirm,
      ),
      _ => (
        l10n.cardRenewalPayInCarTitle,
        l10n.cardRenewalPayInCarBody,
        null,
        null,
        null,
      ),
    };
    return Container(
      key: const ValueKey('card-renewal-note'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Text(title, style: reservationText(15, weight: FontWeight.w700)),
          if (title != null && body != null) const SizedBox(height: 4),
          if (body != null) Text(body, style: reservationText(14)),
          if (button != null) ...[
            const SizedBox(height: 12),
            ButtonMinHeight(
              width: double.infinity,
              height: 48,
              child: TextButton(
                key: key,
                onPressed: onTap,
                style: TextButton.styleFrom(
                  backgroundColor: kReservationAccent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  button,
                  style: reservationText(
                    15,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
