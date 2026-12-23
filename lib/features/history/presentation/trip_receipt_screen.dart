import 'package:flutter/material.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/application/invoice_download.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P1b (owner 2026-12-16, approved picture "receipt v2"): the simple
/// receipt of a past ride, from its details page. Its numbers are the
/// server's receipt (`GET /trips/{tripId}/receipt`); the rating is the
/// details page's (same [model]).
class TripReceiptScreen extends StatelessWidget {
  const TripReceiptScreen({
    super.key,
    required this.ride,
    required this.model,
    this.saveInvoice,
  });

  final Reservation ride;
  final TripDetailsModel model;
  final InvoiceSaver? saveInvoice;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: kReservationSoft,
      appBar: AppBar(
        backgroundColor: kReservationSoft,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          l10n.receiptHeading,
          style: reservationText(17, weight: FontWeight.w700),
        ),
      ),
      body: ListenableBuilder(
        listenable: model,
        builder: (context, _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l10n = context.l10n;
    final receipt = model.receipt;
    final base = receipt?.base;
    final picked = receipt?.pickedUp ?? model.facts?.pickedUp ?? true;
    final category = TripText.category(ride);
    final name = model.source.riderFirstName().trim();
    final total = base?.total;
    final credit = base?.moveraCredit;
    final paid = total != null && credit != null ? total - credit : total;
    // Job 21: left out when it is more than the total shown (Fable 2).
    final part = base?.longerRide;
    final fits = (part?.amountMinor ?? 0) <= (paid?.amountMinor ?? 0);
    final longer = fits ? part : null;
    final oldFee = base?.oldFee;
    final noFee = total != null && oldFee != null ? total - oldFee : total;
    final length = RideRouteSummary(
      seconds: receipt?.durationSeconds,
    ).label(l10n);
    final driver = receipt?.driverFirstName;
    final rating = receipt?.driverRating;
    final number = base?.receiptNumber;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: PastRideRouteMap(
            tripId: model.tripId,
            pickup: ride.pickup,
            destination: ride.destination,
            height: 150,
            loader: model.source.path,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          TripText.when(receipt?.startedAt ?? ride.scheduledPickupAt, category),
          style: reservationText(13.5, color: kReservationMuted),
        ),
        if (picked) ...[
          const SizedBox(height: 4),
          Text(
            name.isEmpty ? l10n.tripThanks : l10n.tripThanksName(name),
            style: reservationText(20, weight: FontWeight.w700),
          ),
        ],
        if (paid != null) ...[
          const SizedBox(height: 6),
          Text(
            TripText.money(paid),
            key: const ValueKey('trip-receipt-total'),
            style: reservationText(30, weight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 14),
        TripCard(
          children: [
            if (total != null)
              TripMoneyLine(
                label: picked ? l10n.tripReceiptRide : l10n.tripCancellationFee,
                // Job 21: the ride, the longer ride and an old fee add up to
                // the total.
                value: TripText.money(
                  longer == null ? noFee! : noFee! - longer,
                ),
              ),
            if (longer != null)
              TripMoneyLine(
                key: const ValueKey('receipt-longer-ride'),
                label: l10n.longRideLine,
                value: TripText.money(longer),
              ),
            ?tripOldFeeRow(l10n, base),
            if (credit != null)
              TripMoneyLine(
                label: l10n.receiptMoveraPromotion,
                value: TripText.minus(credit),
                color: const Color(0xFF1E7B4F),
              ),
            if (paid != null)
              TripMoneyLine(
                label: l10n.total,
                value: TripText.money(paid),
                strong: true,
              ),
            ...tripPaidRows(context, base, reload: model.load),
            if (base?.cardPaidNothing != true)
              Text(
                TripText.payment(receipt, ride),
                style: reservationText(13.5, color: kReservationMuted),
              ),
          ],
        ),
        if (picked) ...[
          const SizedBox(height: 12),
          TripCard(
            children: [
              TripRoute(
                ride: ride,
                start: receipt?.startedAt,
                end: receipt?.endedAt,
              ),
              const SizedBox(height: 4),
              Text(
                [category, if (length != null) length].join(' · '),
                style: reservationText(13.5, color: kReservationMuted),
              ),
              if (driver != null)
                Padding(
                  key: const ValueKey('trip-receipt-driver'),
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Text(
                        '${l10n.driver} $driver',
                        style: reservationText(14, weight: FontWeight.w600),
                      ),
                      if (rating != null) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: Color(0xFFF5B301),
                        ),
                        Text(
                          L10n.formatDecimal(rating),
                          style: reservationText(14, weight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TripRatingBox(model: model),
        ],
        if (number != null) ...[
          const SizedBox(height: 12),
          Text(
            '${l10n.receiptNumberLabel} $number',
            style: reservationText(13.5, color: kReservationMuted),
          ),
        ],
        if (receipt?.invoiceAvailable == true) ...[
          const SizedBox(height: 16),
          TripInvoiceButton(
            source: model.source,
            tripId: model.tripId,
            save: saveInvoice,
            large: true,
          ),
        ],
      ],
    );
  }
}
