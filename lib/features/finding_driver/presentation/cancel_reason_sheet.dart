import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Asks why the rider is cancelling.
///
/// With [committed] false (Waiting, reservations) this sheet is the last
/// step before the cancel: Keep ride or dismissing keeps the ride.
///
/// With [committed] true (Finding, cancel-first) the cancel already
/// happened and the reason is optional feedback: there is no Keep ride, and
/// Skip, Send or dismissing all return a cancelled outcome (Send carries the
/// chosen reason).
Future<CancelOutcome> showCancelReasonSheet(
  BuildContext context, {
  required CancelPhase phase,
  bool committed = false,
  bool offerDestinationChange = false,
  bool offerPickupAdjust = false,
  Iterable<String>? publishedReasons,
  String? subtitle,
  String? note,
  String? confirmLabel,
  Widget? header,
}) async {
  SheetCoordinator.instance.open(RideSheet.cancelReason);
  final result = await MoveraSheet.show<CancelOutcome>(
    context: context,
    builder: (_) => CancelReasonSheet(
      phase: phase,
      committed: committed,
      offerDestinationChange: offerDestinationChange,
      offerPickupAdjust: offerPickupAdjust,
      publishedReasons: publishedReasons,
      subtitle: subtitle,
      note: note,
      confirmLabel: confirmLabel,
      header: header,
    ),
  );
  SheetCoordinator.instance.close(RideSheet.cancelReason);
  if (committed) return result ?? const CancelOutcome.cancel();
  // Dismissing/backing out never cancels a ride. Cancellation is only
  // committed by an explicit final action inside this sheet.
  return result ?? const CancelOutcome.keep();
}

class CancelReasonSheet extends StatefulWidget {
  const CancelReasonSheet({
    super.key,
    required this.phase,
    this.committed = false,
    this.offerDestinationChange = false,
    this.offerPickupAdjust = false,
    this.publishedReasons,
    this.subtitle,
    this.note,
    this.confirmLabel,
    this.header,
  });

  /// v0.18.186 (contract.json#cancelScreens): the case's own line under the
  /// title, the info note (the server's fee text), the cancel button text
  /// (with the fee when one applies) and an optional card (the driver).
  final String? subtitle;
  final String? note;
  final String? confirmLabel;
  final Widget? header;

  final CancelPhase phase;

  /// The reason codes the trip's zone publishes (rider-u105); null offers
  /// the shipped list.
  final Iterable<String>? publishedReasons;

  /// Q2: picking "Destination needs to be changed" offers the route change
  /// instead (the rider can still cancel). Only where the ride is still
  /// live, so never with [committed].
  final bool offerDestinationChange;

  /// Owner 2026-11-30: picking "Pickup point is incorrect" offers the
  /// existing pickup move instead (same box). Never with [committed].
  final bool offerPickupAdjust;

  /// The cancel is already committed; the reason is optional feedback.
  final bool committed;

  @override
  State<CancelReasonSheet> createState() => _CancelReasonSheetState();
}

class _CancelReasonSheetState extends State<CancelReasonSheet> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inset = MediaQuery.paddingOf(context).bottom;
    final reasons = CancellationReason.forPhase(
      widget.phase,
      published: widget.publishedReasons,
    );
    final committed = widget.committed;
    final phase = widget.phase;
    // v0.18.186 (contract.json#cancelScreens, mockup-v1): the new look; the
    // reasons stay optional, every amount is the caller's server text.
    final title = committed
        ? l10n.whyCancelling
        : phase == CancelPhase.inTrip
        ? l10n.whyEndingTrip
        : phase == CancelPhase.reservation
        ? l10n.scCancelScheduledTitle
        : l10n.cancelRideQ;
    final subtitle =
        widget.subtitle ??
        (committed
            ? l10n.cancelWhyCommitted
            : phase == CancelPhase.reservation
            ? l10n.cancelWhyReservation
            : phase == CancelPhase.inTrip
            ? l10n.cancelWhyInTrip
            : l10n.cancelWhyMatching);
    String label(CancellationReason r) =>
        phase == CancelPhase.matched &&
            r.id == CancellationReason.driverNotSuitable.id
        ? l10n.scReasonDriverOrCarNotSuitable
        : r.label;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CancelSheetHeader(
              title: title,
              subtitle: subtitle,
              onClose: () => Navigator.pop(
                context,
                committed
                    ? const CancelOutcome.cancel()
                    : const CancelOutcome.keep(),
              ),
            ),
            if (widget.header != null) ...[
              const SizedBox(height: 14),
              widget.header!,
            ],
            CancelReasonList(
              reasons: [for (final r in reasons) (r.id, label(r))],
              selected: _selected,
              onSelect: (code) => setState(() => _selected = code),
            ),
            if (widget.offerDestinationChange &&
                !committed &&
                _selected == CancellationReason.destinationChange.id)
              CancelInsteadOffer(
                boxKey: const ValueKey('cancel-change-destination-offer'),
                buttonKey: const ValueKey('cancel-change-destination'),
                question: l10n.changeDestinationInstead,
                action: l10n.changeDestination,
                onTap: () => Navigator.pop(
                  context,
                  const CancelOutcome.changeDestination(),
                ),
              ),
            if (widget.offerPickupAdjust &&
                !committed &&
                _selected == CancellationReason.pickupIncorrect.id)
              CancelInsteadOffer(
                boxKey: const ValueKey('cancel-adjust-pickup-offer'),
                buttonKey: const ValueKey('cancel-adjust-pickup'),
                question: l10n.adjustPickupInstead,
                action: l10n.liveAdjustPickupButton,
                onTap: () =>
                    Navigator.pop(context, const CancelOutcome.adjustPickup()),
              ),
            if (widget.note != null) ...[
              const SizedBox(height: 12),
              CancelNote(
                text: widget.note!,
                noteKey: const ValueKey('cancel-reason-note'),
              ),
            ],
            const SizedBox(height: 16),
            if (committed) ...[
              CancelMainButton(
                key: const ValueKey('cancel-reason-submit'),
                label: l10n.send,
                onPressed: _selected == null
                    ? null
                    : () => Navigator.pop(
                        context,
                        CancelOutcome.cancel(reasonId: _selected),
                      ),
              ),
              const SizedBox(height: 4),
              CancelTextButton(
                key: const ValueKey('cancel-reason-skip'),
                label: l10n.skip,
                onPressed: () =>
                    Navigator.pop(context, const CancelOutcome.cancel()),
              ),
            ] else ...[
              CancelMainButton(
                key: const ValueKey('cancel-reason-keep'),
                label: l10n.keepRide,
                onPressed: () =>
                    Navigator.pop(context, const CancelOutcome.keep()),
              ),
              const SizedBox(height: 4),
              CancelTextButton(
                key: const ValueKey('cancel-reason-submit'),
                destructive: true,
                label:
                    widget.confirmLabel ??
                    (phase == CancelPhase.inTrip
                        ? l10n.endTrip
                        : l10n.cancelTrip),
                onPressed: () => Navigator.pop(
                  context,
                  CancelOutcome.cancel(reasonId: _selected),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Q2: "Change destination instead?" (and, owner 2026-11-30, "Adjust pickup
/// instead?") with a button into that flow.
class CancelInsteadOffer extends StatelessWidget {
  const CancelInsteadOffer({
    super.key,
    required this.boxKey,
    required this.buttonKey,
    required this.question,
    required this.action,
    required this.onTap,
  });

  final Key boxKey;
  final Key buttonKey;
  final String question;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: boxKey,
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2F8),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              question,
              style: GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1D252C),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: buttonKey,
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF11181D),
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              action,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
