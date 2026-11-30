import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Confirm cancel, then collect the rider's final decision.
///
/// This helper is intentionally side-effect free until the final reason/skip
/// step returns a cancellation outcome. Closing either sheet or choosing
/// Keep ride must leave matching/active-trip state untouched.
Future<CancelOutcome> showCancelRideSheet(
  BuildContext context, {
  required bool takingLonger,
  CancelPhase phase = CancelPhase.searching,
  Future<void> Function()? onCancelConfirmed,
  String? feeNote,
  bool offerDestinationChange = false,
}) async {
  // v0.18.186 (contract.json#cancelScreens, mockup "driver on the way"): with
  // a driver on the way it is ONE sheet: the case line, the optional
  // reasons, the server's fee note, Behåll resan / Avboka resan.
  if (phase == CancelPhase.matched) {
    final outcome = await showCancelReasonSheet(
      context,
      phase: phase,
      offerDestinationChange: offerDestinationChange,
      subtitle: context.l10n.cancelBodyMatched,
      note: feeNote,
    );
    if (outcome.cancelled && onCancelConfirmed != null) {
      await onCancelConfirmed();
    }
    return outcome;
  }
  final picked = ValueNotifier<String?>(null);
  SheetCoordinator.instance.open(RideSheet.cancel);
  final confirmed = await MoveraSheet.show<bool>(
    context: context,
    swipeDismissible: false,
    barrierDismissible: false,
    builder: (_) => CancelRideSheet(
      takingLonger: takingLonger,
      phase: phase,
      feeNote: feeNote,
      reasonOut: picked,
    ),
  );
  SheetCoordinator.instance.close(RideSheet.cancel);
  if (confirmed != true || !context.mounted) {
    return const CancelOutcome.keep();
  }

  // v0.18.186: while searching the reasons are on the sheet itself.
  if (phase == CancelPhase.searching) {
    if (onCancelConfirmed != null) await onCancelConfirmed();
    return CancelOutcome.cancel(reasonId: picked.value);
  }

  final outcome = await showCancelReasonSheet(
    context,
    phase: phase,
    offerDestinationChange: offerDestinationChange,
  );
  if (outcome.changeDestination) return outcome;
  if (!outcome.cancelled) return const CancelOutcome.keep();

  // Legacy callback remains supported, but now fires only after the rider
  // completed the final cancellation action.
  if (onCancelConfirmed != null) {
    await onCancelConfirmed();
  }
  return outcome;
}

/// Finding (cancel-first): "Cancel ride?" whose Cancel request commits the
/// cancel at once by running [commit] while the sheet shows progress.
///
/// Returns true once [commit] reported the cancel as committed. Wait for
/// driver, Close, or a driver match arriving before the rider confirmed
/// ([driverMatched] turning true, RIDE-15) close the sheet with false, so the
/// rider never cancels an accepted ride with "still searching" wording. The
/// optional why-sheet is shown by the caller afterwards, as feedback only.
Future<bool> showCancelSearchSheet(
  BuildContext context, {
  required bool takingLonger,
  required Future<bool> Function() commit,
  ValueListenable<bool>? driverMatched,
  String? feeNote,
  Widget? upgradeCard,
  ValueNotifier<String?>? reasonOut,
  Iterable<String>? publishedReasons,
}) async {
  SheetCoordinator.instance.open(RideSheet.cancel);
  final committed = await MoveraSheet.show<bool>(
    context: context,
    swipeDismissible: false,
    barrierDismissible: false,
    builder: (_) => CancelRideSheet(
      takingLonger: takingLonger,
      phase: CancelPhase.searching,
      onConfirm: commit,
      driverMatched: driverMatched,
      // v0.18.152: a booked ride's cancel line (the server's preview).
      feeNote: feeNote,
      upgradeCard: upgradeCard,
      reasonOut: reasonOut,
      publishedReasons: publishedReasons,
    ),
  );
  SheetCoordinator.instance.close(RideSheet.cancel);
  return committed == true;
}

class CancelRideSheet extends StatefulWidget {
  const CancelRideSheet({
    super.key,
    required this.takingLonger,
    this.phase = CancelPhase.searching,
    this.onConfirm,
    this.driverMatched,
    this.feeNote,
    this.upgradeCard,
    this.reasonOut,
    this.publishedReasons,
  });

  /// v0.18.186 (contract.json#upgradeWhileSearching): the upgrade card the
  /// "taking long" sheet shows (mockup d2); null = no offer.
  final Widget? upgradeCard;

  /// v0.18.186: where the optional reason picked here is written.
  final ValueNotifier<String?>? reasonOut;

  /// The zone's published reason codes (rider-u105).
  final Iterable<String>? publishedReasons;

  final bool takingLonger;
  final CancelPhase phase;

  /// The cancel fee the rider would pay now, worked out before they
  /// confirm (contract v0.3.0 §5, `rider.cancelFees`). Null: not shown.
  final String? feeNote;

  /// When set, Cancel request runs this (showing progress) and the sheet
  /// closes with its result. Otherwise the sheet just closes with true.
  final Future<bool> Function()? onConfirm;

  /// Closes the sheet (with false) once it turns true, unless a confirmed
  /// cancel is already being sent.
  final ValueListenable<bool>? driverMatched;

  @override
  State<CancelRideSheet> createState() => _CancelRideSheetState();
}

class _CancelRideSheetState extends State<CancelRideSheet> {
  bool _busy = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.driverMatched?.addListener(_onDriverMatched);
    if (widget.driverMatched?.value == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onDriverMatched());
    }
  }

  @override
  void dispose() {
    widget.driverMatched?.removeListener(_onDriverMatched);
    super.dispose();
  }

  void _onDriverMatched() {
    if (widget.driverMatched?.value != true || _busy) return;
    _close(false);
  }

  void _close(bool result) {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.pop(context, result);
  }

  Future<void> _confirm() async {
    final commit = widget.onConfirm;
    if (commit == null) {
      _close(true);
      return;
    }
    if (_busy || _closed) return;
    setState(() => _busy = true);
    var committed = false;
    try {
      committed = await commit();
    } finally {
      if (mounted) _close(committed);
    }
  }

  /// v0.18.186 (contract.json#cancelScreens): the optional reason picked on
  /// the searching sheet (sent after the cancel as feedback).
  String? _reason;

  /// v0.18.186: the "taking long" sheet with the upgrade card shows first;
  /// its "Avboka" opens the reasons.
  bool _showReasons = false;

  Future<void> _confirmWithReason() async {
    widget.reasonOut?.value = _reason;
    await _confirm();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final takingLonger = widget.takingLonger;
    final phase = widget.phase;
    final inset = MediaQuery.paddingOf(context).bottom;
    final matched = phase == CancelPhase.matched;
    final inTrip = phase == CancelPhase.inTrip;
    final searching = phase == CancelPhase.searching;
    final upgrade = widget.upgradeCard;
    // Mockup d2: taking long with an upgrade offer comes first.
    final upgradeFirst =
        searching && takingLonger && upgrade != null && !_showReasons;
    final String title;
    final String body;
    if (upgradeFirst) {
      title = l10n.scTakingLongTitle;
      body = l10n.scTakingLongSub;
    } else if (inTrip) {
      title = l10n.endTripHereQ;
      body = l10n.cancelBodyInTrip;
    } else if (matched) {
      title = l10n.cancelRideQ;
      body = l10n.cancelBodyMatched;
    } else {
      title = l10n.cancelRideQ;
      body = widget.feeNote == null
          ? l10n.scCancelSearchingSub
          : l10n.cancelBodySearching;
    }
    final reasons = searching && !upgradeFirst
        ? [
            for (final r in CancellationReason.forPhase(
              CancelPhase.searching,
              published: widget.publishedReasons,
            ))
              (r.id, r.label),
          ]
        : const <(String, String)>[];
    final keepLabel = (matched || inTrip)
        ? l10n.keepRide
        : upgradeFirst
        ? l10n.keepSearching
        : l10n.keepRide;
    final cancelLabel = inTrip
        ? l10n.endTripHere
        : upgradeFirst
        ? l10n.scSearchingCancel
        : l10n.cancelTrip;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CancelSheetHeader(
              title: title,
              subtitle: body,
              onClose: _busy ? null : () => _close(false),
            ),
            if (upgradeFirst) ...[const SizedBox(height: 16), upgrade],
            if (reasons.isNotEmpty)
              CancelReasonList(
                reasons: reasons,
                selected: _reason,
                onSelect: (code) => setState(() => _reason = code),
              ),
            if (widget.feeNote != null && !upgradeFirst) ...[
              const SizedBox(height: 12),
              CancelNote(
                text: widget.feeNote!,
                noteKey: const ValueKey('cancel-fee-note'),
              ),
            ],
            const SizedBox(height: 18),
            CancelMainButton(
              key: const ValueKey('cancel-ride-keep'),
              label: keepLabel,
              onPressed: _busy ? null : () => _close(false),
            ),
            const SizedBox(height: 4),
            CancelTextButton(
              key: const ValueKey('cancel-ride-confirm'),
              destructive: true,
              label: cancelLabel,
              busy: _busy,
              busyLabel: inTrip ? l10n.endingTrip : l10n.cancelling,
              onPressed: upgradeFirst
                  ? () => setState(() => _showReasons = true)
                  : _confirmWithReason,
            ),
          ],
        ),
      ),
    );
  }
}
