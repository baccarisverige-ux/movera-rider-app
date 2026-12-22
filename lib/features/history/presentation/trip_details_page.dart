import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/application/invoice_download.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// P1b (owner 2026-12-16, contract 0.18.226; approved pictures "trip page
/// v2" and cancelled a–d): a past ride's details, opened from Activity.
/// The map, who drove, the money, the route, the rating, then View
/// receipt, Get help and Lost items. A ride cancelled before the pickup
/// has no receipt row (unless a fee receipt exists), no invoice, no lost
/// items and no rating.
class TripDetailsPage extends StatefulWidget {
  const TripDetailsPage({
    super.key,
    required this.ride,
    this.source,
    this.saveInvoice,
  });

  final Reservation ride;

  /// The server (tests give their own).
  final TripDetailsSource? source;
  final InvoiceSaver? saveInvoice;

  /// Booked rides carry the trip id; ride-now rides `ondemand-<tripId>`.
  static String tripIdOf(Reservation ride) =>
      ride.reservationId.replaceFirst('ondemand-', '');

  @override
  State<TripDetailsPage> createState() => _TripDetailsPageState();
}

class _TripDetailsPageState extends State<TripDetailsPage> {
  late final TripDetailsModel _model = TripDetailsModel(
    source: widget.source ?? ApiTripDetailsSource(),
    tripId: TripDetailsPage.tripIdOf(widget.ride),
  )..load();

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  Reservation get _ride => widget.ride;

  /// Cancelled before the pickup (the server's word first).
  bool get _cancelledBeforePickup {
    final picked = _model.facts?.pickedUp ?? _model.receipt?.pickedUp;
    if (picked != null) return !picked;
    return _ride.status == ReservationStatus.cancelled && !_ride.endedEarly;
  }

  bool get _pickedUp {
    final picked = _model.facts?.pickedUp ?? _model.receipt?.pickedUp;
    if (picked != null) return picked;
    // An older server: a completed ride had its pickup.
    return _ride.status == ReservationStatus.completed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      key: const ValueKey('trip-details-page'),
      backgroundColor: kReservationSoft,
      appBar: AppBar(
        backgroundColor: kReservationSoft,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          l10n.tripDetails,
          style: reservationText(17, weight: FontWeight.w700),
        ),
      ),
      body: ListenableBuilder(
        listenable: _model,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: PastRideRouteMap(
                tripId: _model.tripId,
                pickup: _ride.pickup,
                destination: _ride.destination,
                height: 180,
                loader: _model.source.path,
              ),
            ),
            const SizedBox(height: 14),
            _heading(context),
            const SizedBox(height: 14),
            _money(context),
            const SizedBox(height: 12),
            TripCard(
              children: [
                TripRoute(
                  ride: _ride,
                  start: _model.receipt?.startedAt,
                  end: _model.receipt?.endedAt,
                ),
              ],
            ),
            const SizedBox(height: 12),
            TripRatingBox(model: _model),
            const SizedBox(height: 4),
            ..._rows(context),
          ],
        ),
      ),
    );
  }

  Widget _heading(BuildContext context) {
    final l10n = context.l10n;
    final receipt = _model.receipt;
    final driver = receipt?.driverFirstName ?? _ride.driver?.firstName;
    final status = ReservationFormat.historyStatus(_ride);
    final category = TripText.category(_ride);
    final named = driver != null && driver.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                named ? l10n.tripRideWith(driver) : category,
                style: reservationText(20, weight: FontWeight.w700),
              ),
            ),
            if (status != null) ReservationHistoryStatusChip(label: status),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          TripText.when(
            receipt?.startedAt ?? _ride.scheduledPickupAt,
            // Without a driver name the title is the category: not twice.
            named ? category : null,
          ),
          style: reservationText(13.5, color: kReservationMuted),
        ),
      ],
    );
  }

  Widget _money(BuildContext context) {
    final l10n = context.l10n;
    final receipt = _model.receipt;
    if (_cancelledBeforePickup) return _cancelled(context);
    final rideOnly = receipt?.base.rideOnly;
    final oldFee = tripOldFeeRow(l10n, receipt?.base);
    final credit = receipt?.base.moveraCredit;
    final longer = receipt?.base.longerRide;
    final paid = receipt?.base.riderTotal;
    final byCard = credit != null && receipt?.base.paidByCard == true;
    final promotion = credit == null
        ? null
        : TripMoneyLine(
            key: const ValueKey('trip-promotion'),
            label: l10n.receiptMoveraPromotion,
            value: TripText.minus(credit),
            color: const Color(0xFF1E7B4F),
          );
    final length = RideRouteSummary(
      seconds: receipt?.durationSeconds,
    ).label(l10n);
    return TripCard(
      children: [
        // Plan job 3: a promotion on a card ride. The total is what the
        // rider pays, so the ride and the promotion stand above it. An old
        // fee paid with this ride stands there too: it is in the total.
        if (rideOnly != null && (byCard || oldFee != null))
          TripMoneyLine(
            key: const ValueKey('trip-ride'),
            label: l10n.tripReceiptRide,
            value: TripText.money(rideOnly),
          ),
        if (longer != null)
          TripMoneyLine(
            key: const ValueKey('receipt-longer-ride'),
            label: l10n.longRideLine,
            value: TripText.money(longer),
          ),
        ?oldFee,
        if (byCard) promotion!,
        TripMoneyLine(
          key: const ValueKey('trip-total'),
          label: l10n.total,
          value: paid != null
              ? TripText.money(paid)
              : ReservationFormat.price(_ride),
          strong: true,
        ),
        if (!byCard) ?promotion,
        ...tripPaidRows(context, receipt?.base, reload: _model.load),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            [
              TripText.payment(receipt, _ride),
              ?length,
            ].where((part) => part.isNotEmpty).join(' · '),
            style: reservationText(13.5, color: kReservationMuted),
          ),
        ),
        if (receipt?.invoiceAvailable == true) ...[
          const SizedBox(height: 12),
          TripInvoiceButton(
            source: _model.source,
            tripId: _model.tripId,
            save: widget.saveInvoice,
          ),
        ],
      ],
    );
  }

  /// Approved pictures cancelled a–d: the fee (or none, or refunded), who
  /// and why in the existing words, and when.
  Widget _cancelled(BuildContext context) {
    final l10n = context.l10n;
    final fee = _ride.cancellationFee;
    final refunded = _ride.refundedToWallet;
    final reversed = _ride.noShowReversed || refunded != null;
    final hasFee = fee != null && fee.isPositive;
    final who = _model.facts?.status;
    final whoWord = who != null && who.startsWith('cancelled')
        ? statusWord(l10n, 'tripStatus', who)
        : null;
    final raw = _ride.cancellationReason?.trim();
    final reason = raw == null || raw.isEmpty
        ? null
        : ReservationFormat.knownReasonLabel(raw);
    final at = _ride.cancelledAt;
    final muted = reservationText(13.5, color: kReservationMuted);
    return TripCard(
      children: [
        if (reversed && (refunded ?? fee) != null)
          TripMoneyLine(
            key: const ValueKey('trip-fee-refunded'),
            label: l10n.tripFeeRefunded,
            value: TripText.money((refunded ?? fee)!),
            strong: true,
          )
        else if (hasFee)
          TripMoneyLine(
            key: const ValueKey('trip-cancel-fee'),
            label: l10n.tripCancellationFee,
            value: TripText.money(fee),
            strong: true,
          )
        else
          TripMoneyLine(
            key: const ValueKey('trip-no-fee'),
            label: l10n.cancelledNoFee,
            value: TripText.money(
              Money(0, fee?.currency ?? Money.defaultCurrency),
            ),
            strong: true,
          ),
        if (hasFee && !reversed) ...[
          ?tripNotPaidRow(context, _model.receipt?.base, reload: _model.load),
          if (TripText.payment(_model.receipt, _ride) case final by
              when by.isNotEmpty)
            Text(by, style: muted),
        ],
        if (whoWord != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(whoWord, style: muted),
          ),
        if (reason != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${l10n.endedEarlyReason}: $reason',
              key: const ValueKey('trip-cancel-reason'),
              style: muted,
            ),
          ),
        if (at != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.tripCancelledAt(ReservationFormat.time(at.toLocal())),
              style: muted,
            ),
          ),
      ],
    );
  }

  List<Widget> _rows(BuildContext context) {
    final l10n = context.l10n;
    final receipt = _model.receipt;
    return [
      if (receipt != null)
        TripRow(
          key: const ValueKey('trip-row-receipt'),
          icon: Icons.receipt_long_outlined,
          label: l10n.tripShowReceipt,
          onTap: () => Navigator.push(
            context,
            RightToLeftTransition(
              TripReceiptScreen(
                ride: _ride,
                model: _model,
                saveInvoice: widget.saveInvoice,
              ),
            ),
          ),
        ),
      TripRow(
        key: const ValueKey('trip-row-help'),
        icon: Icons.help_outline_rounded,
        label: l10n.getHelpWithRide,
        onTap: () => _help(null),
      ),
      if (_pickedUp)
        TripRow(
          key: const ValueKey('trip-row-lost'),
          icon: Icons.work_outline_rounded,
          label: l10n.tripLostItems,
          onTap: () => _help('lost_item'),
        ),
    ];
  }

  void _help(String? choice) => Navigator.push(
    context,
    RightToLeftTransition(RideHelpScreen(ride: _ride, initialChoice: choice)),
  );
}
