import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/application/invoice_download.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/not_paid_yet_row.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P1b: the card around a group of lines (money, rating).
class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: kReservationLine),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// One "label ... amount" line.
class TripMoneyLine extends StatelessWidget {
  const TripMoneyLine({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.color = kReservationInk,
  });

  final String label;
  final String value;
  final bool strong;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final weight = strong ? FontWeight.w700 : FontWeight.w500;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: reservationText(14.5, weight: weight)),
          ),
          Text(
            value,
            style: reservationText(14.5, weight: weight, color: color),
          ),
        ],
      ),
    );
  }
}

/// Under the total: the wallet part, what the card or the car paid, what is
/// not paid yet (it opens Wallet, then [reload]) and the money given back.
List<Widget> tripPaidRows(
  BuildContext context,
  ServerReceipt? receipt, {
  required VoidCallback reload,
}) {
  final l10n = context.l10n;
  final wallet = receipt?.walletPart;
  final car = wallet == null ? null : receipt?.carPaid;
  return [
    if (wallet != null)
      TripMoneyLine(
        key: const ValueKey('trip-wallet-paid'),
        label: l10n.moveraWallet,
        value: TripText.money(wallet),
      ),
    if (receipt?.cardRow case final card?)
      TripMoneyLine(
        key: const ValueKey('trip-card-paid'),
        label: cardMethodLabel(receipt?.paymentMethod),
        value: TripText.money(card),
      ),
    if (car != null)
      TripMoneyLine(
        key: const ValueKey('trip-car-paid'),
        label: l10n.receiptPaidToDriver,
        value: TripText.money(car),
      ),
    ?tripNotPaidRow(context, receipt, reload: reload),
    if (receipt?.refunded case final back?)
      TripMoneyLine(
        key: const ValueKey('trip-refunded'),
        label: l10n.receiptRefunded,
        value: TripText.minus(back),
      ),
  ];
}

/// What is still to be paid by card, null when nothing is.
Widget? tripNotPaidRow(
  BuildContext context,
  ServerReceipt? receipt, {
  required VoidCallback reload,
}) => switch (receipt?.cardOpen) {
  final open? => NotPaidYetRow(
    onReturn: reload,
    child: TripMoneyLine(
      key: const ValueKey('trip-not-paid'),
      label: context.l10n.receiptNotPaidYet,
      value: TripText.money(open),
      strong: true,
    ),
  ),
  _ => null,
};

/// Above the total: an old unpaid fee paid with this ride.
Widget? tripOldFeeRow(AppLocalizations l10n, ServerReceipt? receipt) =>
    switch (receipt?.oldFee) {
      final fee? => TripMoneyLine(
        key: const ValueKey('trip-old-fee'),
        label: l10n.receiptDebtIncluded,
        value: TripText.money(fee),
      ),
      _ => null,
    };

/// Small helpers shared by the details page and the receipt.
abstract final class TripText {
  /// "Visa •••• 4242" from the receipt's card; else the ride's own label.
  /// W2 (owner Q2): a wallet trip (`apple_pay` / `google_pay`) reads
  /// "Apple Pay · Visa •••• 4242" with the card's digits, else "Apple Pay".
  /// Empty when the server says that the card paid nothing.
  static String payment(TripReceipt? receipt, Reservation ride) {
    if (receipt?.base.cardPaidNothing == true) return '';
    final wallet = switch (receipt?.base.paymentMethod) {
      'apple_pay' => 'Apple Pay',
      'google_pay' => 'Google Pay',
      _ => null,
    };
    final last4 = receipt?.cardLast4;
    if (last4 != null) {
      final brand = receipt?.cardBrand ?? '';
      final name = brand.isEmpty
          ? ''
          : '${brand[0].toUpperCase()}${brand.substring(1)} ';
      final card = '$name•••• $last4';
      return wallet == null ? card : '$wallet · $card';
    }
    return wallet ?? paymentLabelFor(ride.paymentMethod);
  }

  /// "16 dec. 2026 · 14:05 · Komfort" (without the category when null).
  static String when(DateTime at, String? category) => [
    L10n.formatDate(at, 'd MMM y'),
    ReservationFormat.time(at),
    ?category,
  ].join(' · ');

  /// The ride's name: ONE source on the page and the receipt, the same as
  /// the Activity card (the app's translated name of the ride's category;
  /// every ride has it, also a free cancel without a receipt).
  static String category(Reservation ride) => rideNameFor(ride.categoryName);

  static String money(Money amount) => ReservationFormat.money(amount);

  /// The promotion line as a minus amount.
  static String minus(Money amount) => '−${money(amount)}';
}

/// "Rate your ride" (stars) or "Your rating" (final), from [model].
class TripRatingBox extends StatelessWidget {
  const TripRatingBox({super.key, required this.model});

  final TripDetailsModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mine = model.myStars;
    final message = model.rateMessage;
    if (mine == null && !model.canRate && message == null) {
      return const SizedBox.shrink();
    }
    return TripCard(
      key: ValueKey(mine != null ? 'trip-my-rating' : 'trip-rate-box-card'),
      children: [
        Text(
          mine != null ? l10n.tripYourRating : l10n.tripRateYourRide,
          style: reservationText(15, weight: FontWeight.w700),
        ),
        if (mine != null)
          Semantics(
            label: l10n.ratingStarsValue(mine),
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  for (var i = 1; i <= 5; i++)
                    Icon(
                      i <= mine
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: const Color(0xFFF5B301),
                      size: 30,
                    ),
                ],
              ),
            ),
          )
        else if (model.canRate) ...[
          Row(
            key: const ValueKey('trip-rate-box'),
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: ValueKey('trip-rate-star-$i'),
                  tooltip: l10n.ratingStarsValue(i),
                  onPressed: model.rating ? null : () => model.choose(i),
                  icon: Icon(
                    i <= (model.chosen ?? 0)
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: i <= (model.chosen ?? 0)
                        ? const Color(0xFFF5B301)
                        : kReservationMuted,
                    size: 32,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ButtonMinHeight(
            height: 44,
            child: ElevatedButton(
              key: const ValueKey('trip-rate-send'),
              onPressed: model.rating || model.chosen == null
                  ? null
                  : model.send,
              style: ElevatedButton.styleFrom(
                backgroundColor: kReservationCta,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                l10n.send,
                style: reservationText(
                  14.5,
                  weight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              message,
              key: const ValueKey('trip-rate-message'),
              style: reservationText(13.5, color: kReservationMuted),
            ),
          ),
      ],
    );
  }
}

/// "Download invoice" (Fable rider ruling Q1): nothing is read before the
/// tap; one tap = one download (off while it runs); a 409 shows the
/// contract words of its reason, any other failure a plain retry text.
class TripInvoiceButton extends StatefulWidget {
  const TripInvoiceButton({
    super.key,
    required this.source,
    required this.tripId,
    this.save,
    this.large = false,
  });

  final TripDetailsSource source;
  final String tripId;
  final InvoiceSaver? save;
  final bool large;

  /// The words for a refused download.
  static String refusal(AppLocalizations l10n, Object error) {
    if (error is ApiError && error.statusCode == 409) {
      switch (error.reason) {
        case 'no_invoice_for_trip':
          return l10n.tripInvoiceNone;
        case 'invoice_vat_rules_missing':
        case 'invoice_seller_vat_unknown':
        case 'invoice_seller_details_missing':
          return l10n.tripInvoiceNotYet;
        // G11: the trip's payment is not taken yet; the rider taps again
        // later (no retry by itself).
        case 'receipt_not_ready':
          return l10n.tripInvoiceReceiptNotReady;
      }
    }
    return l10n.tripInvoiceFailed;
  }

  @override
  State<TripInvoiceButton> createState() => _TripInvoiceButtonState();
}

class _TripInvoiceButtonState extends State<TripInvoiceButton> {
  bool _running = false;
  String? _message;

  Future<void> _download() async {
    if (_running) return;
    setState(() {
      _running = true;
      _message = null;
    });
    String? message;
    try {
      final number = await widget.source.invoiceNumber(widget.tripId);
      final bytes = await widget.source.invoicePdf(widget.tripId, L10n.code);
      if (bytes == null || bytes.isEmpty) {
        message = L10n.current.tripInvoiceFailed;
      } else {
        await (widget.save ?? saveInvoicePdf)(number, bytes);
      }
    } catch (error) {
      message = TripInvoiceButton.refusal(L10n.current, error);
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.large ? 52 : 44,
          child: ElevatedButton.icon(
            key: const ValueKey('trip-invoice-button'),
            onPressed: _running ? null : _download,
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.large
                  ? kReservationCta
                  : kReservationSoft,
              foregroundColor: widget.large ? Colors.white : kReservationInk,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _running
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded, size: 18),
            label: Text(
              l10n.tripInvoiceDownload,
              style: reservationText(
                14.5,
                weight: FontWeight.w600,
                color: widget.large ? Colors.white : kReservationInk,
              ),
            ),
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _message!,
              key: const ValueKey('trip-invoice-message'),
              style: reservationText(13, color: const Color(0xFFB3261E)),
            ),
          ),
      ],
    );
  }
}

/// Pickup and drop-off with their times.
class TripRoute extends StatelessWidget {
  const TripRoute({super.key, required this.ride, this.start, this.end});

  final Reservation ride;
  final DateTime? start;
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    Widget line(IconData icon, String place, DateTime? at) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: kReservationInk),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              L10n.place(place),
              style: reservationText(14, weight: FontWeight.w500, height: 1.3),
            ),
          ),
          if (at != null) ...[
            const SizedBox(width: 8),
            Text(
              ReservationFormat.time(at),
              style: reservationText(13, color: kReservationMuted),
            ),
          ],
        ],
      ),
    );
    final endLabel = ride.endPlace?.label.trim();
    return Column(
      children: [
        line(Icons.circle, ride.pickup.label, start),
        line(
          Icons.square_rounded,
          endLabel != null && endLabel.isNotEmpty
              ? endLabel
              : ride.destination.label,
          end,
        ),
      ],
    );
  }
}

/// A plain row of the page ("View receipt", "Get help", "Lost items").
class TripRow extends StatelessWidget {
  const TripRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: kReservationInk),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: reservationText(15, weight: FontWeight.w500),
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: kReservationMuted),
        ],
      ),
    ),
  );
}
