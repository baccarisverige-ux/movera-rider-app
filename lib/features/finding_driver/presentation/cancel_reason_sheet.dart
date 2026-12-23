import 'package:flutter/material.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_icons.dart';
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
    barrierColor: CancelSheetLook.shade,
    radius: CancelSheetLook.sheetRadius,
    lightPull: true,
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
    void out(CancelOutcome outcome) => Navigator.pop(context, outcome);
    Widget change(String title, String key, CancelOutcome outcome) =>
        CancelSheetBox(
          key: ValueKey('$key-offer'),
          icon: CancelReasonIcon(_selected!, detail: false),
          title: title,
          line: l10n.cancelBoxKeep,
          action: l10n.change,
          actionKey: ValueKey(key),
          onTap: () => out(outcome),
        );
    final box = committed
        ? null
        : widget.offerDestinationChange &&
              _selected == CancellationReason.destinationChange.id
        ? change(
            l10n.changeDestinationInstead,
            'cancel-change-destination',
            const CancelOutcome.changeDestination(),
          )
        : widget.offerPickupAdjust &&
              _selected == CancellationReason.pickupIncorrect.id
        ? change(
            l10n.adjustPickupInstead,
            'cancel-adjust-pickup',
            const CancelOutcome.adjustPickup(),
          )
        : null;
    return CancelSheetFrame(
      scrollKey: const ValueKey('cancel-reason-sheet-scroll'),
      // The server's fee sentence, with the case's own line before it.
      top: CancelSheetTop(
        title: title,
        line: subtitle,
        note: widget.note,
        noteKey: const ValueKey('cancel-reason-note'),
      ),
      middle: [
        if (widget.header case final header?) ...[
          const SizedBox(height: 14),
          header,
        ],
        CancelSheetMiddle(
          box: box,
          reasons: [for (final r in reasons) (r.id, r.label)],
          selected: _selected,
          onSelect: (code) => setState(() => _selected = code),
        ),
      ],
      buttons: committed
          ? [
              CancelSheetKeep(
                key: const ValueKey('cancel-reason-submit'),
                label: l10n.send,
                onPressed: _selected == null
                    ? null
                    : () => out(CancelOutcome.cancel(reasonId: _selected)),
              ),
              const SizedBox(height: CancelSheetLook.cancelGap),
              CancelSheetWords(
                key: const ValueKey('cancel-reason-skip'),
                label: l10n.skip,
                color: CancelSheetLook.ink,
                onPressed: () => out(const CancelOutcome.cancel()),
              ),
            ]
          : [
              CancelSheetKeep(
                key: const ValueKey('cancel-reason-keep'),
                label: l10n.keepRide,
                onPressed: () => out(const CancelOutcome.keep()),
              ),
              const SizedBox(height: CancelSheetLook.cancelGap),
              CancelSheetWords(
                key: const ValueKey('cancel-reason-submit'),
                label:
                    widget.confirmLabel ??
                    (phase == CancelPhase.inTrip
                        ? l10n.endTrip
                        : l10n.cancelSheetConfirm),
                onPressed: () => out(CancelOutcome.cancel(reasonId: _selected)),
              ),
            ],
    );
  }
}
