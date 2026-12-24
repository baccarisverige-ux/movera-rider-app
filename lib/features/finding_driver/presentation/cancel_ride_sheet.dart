import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_icons.dart';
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
  bool offerPickupAdjust = false,
}) async {
  // v0.18.186 (contract.json#cancelScreens, mockup "driver on the way"): with
  // a driver on the way it is ONE sheet: the case line, the optional
  // reasons, the server's fee note, Behåll resan / Avboka resan.
  if (phase == CancelPhase.matched) {
    final outcome = await showCancelReasonSheet(
      context,
      phase: phase,
      offerDestinationChange: offerDestinationChange,
      offerPickupAdjust: offerPickupAdjust,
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
    // Decision 304: its grab line pulls it down, as "Keep ride".
    barrierDismissible: false,
    barrierColor: CancelSheetLook.shade,
    radius: CancelSheetLook.sheetRadius,
    lightPull: true,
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
    offerPickupAdjust: offerPickupAdjust,
  );
  if (outcome.changeDestination || outcome.adjustPickup) return outcome;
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
  VoidCallback? onAdjustPickup,
  VoidCallback? onChangeDestination,
  bool free = false,
}) async {
  SheetCoordinator.instance.open(RideSheet.cancel);
  final committed = await MoveraSheet.show<bool>(
    context: context,
    // Decision 304: its grab line pulls it down, as "Keep ride".
    barrierDismissible: false,
    barrierColor: CancelSheetLook.shade,
    radius: CancelSheetLook.sheetRadius,
    lightPull: true,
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
      onAdjustPickup: onAdjustPickup,
      onChangeDestination: onChangeDestination,
      free: free,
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
    this.onAdjustPickup,
    this.onChangeDestination,
    this.free = false,
  });

  /// Owner 2026-11-30 ("when clic pickup incorrect Ask same way to adjust
  /// pickup"): with "Pickup point is incorrect" picked, "Adjust pickup
  /// instead?" closes the sheet (nothing cancelled) and runs this.
  final VoidCallback? onAdjustPickup;

  /// Decision 302: the same for "Wrong address": the route change.
  final VoidCallback? onChangeDestination;

  /// Whether this cancel costs nothing for sure; only then "free" is said.
  final bool free;

  /// v0.18.186 (contract.json#upgradeWhileSearching): the upgrade offer over
  /// the reasons; null = no offer.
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
    // Pulled down or back: it is closing already.
    if (_closed || !mounted || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _closed = true;
    // L-RIDER-CANCEL-POP: close this sheet only. When another page already
    // stands on top of it (a driver found while "Plan your ride" opened),
    // Navigator.pop would close that page instead; then the sheet's own
    // route is taken out from under it, with the same result.
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      Navigator.pop(context, result);
    } else {
      Navigator.removeRoute<Object?>(context, route, result);
    }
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

  Future<void> _confirmWithReason() async {
    widget.reasonOut?.value = _reason;
    await _confirm();
  }

  /// The box over the reasons (decision 302): the change that keeps the ride
  /// for "Wrong pickup" and "Wrong address", else the upgrade offer.
  Widget? _box(AppLocalizations l10n) {
    Widget change(String title, String key, VoidCallback run) => CancelSheetBox(
      key: ValueKey('$key-offer'),
      icon: CancelReasonIcon(_reason!, detail: false),
      title: title,
      line: l10n.cancelBoxKeep,
      action: l10n.change,
      actionKey: ValueKey(key),
      onTap: _busy
          ? null
          : () {
              _close(false);
              run();
            },
    );
    if (_reason == CancellationReason.pickupIncorrect.id) {
      if (widget.onAdjustPickup case final run?) {
        return change(l10n.adjustPickupInstead, 'cancel-adjust-pickup', run);
      }
    }
    if (_reason == CancellationReason.destinationChange.id) {
      if (widget.onChangeDestination case final run?) {
        return change(
          l10n.changeDestinationInstead,
          'cancel-change-destination',
          run,
        );
      }
    }
    final upgrade = widget.upgradeCard;
    return upgrade == null
        ? null
        : IgnorePointer(ignoring: _busy, child: upgrade);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final phase = widget.phase;
    final inTrip = phase == CancelPhase.inTrip;
    final searching = phase == CancelPhase.searching;
    // L-CANCEL-REASON-BLOCKED: while searching the reason goes after the
    // cancel, and then the server refuses a blocked rider: not asked.
    final asksReason = searching && !RiderModeration.noRideChanges;
    // Only a cancel that costs nothing is called free; else the server's own
    // fee sentence, or no word about money while it has not said one.
    final line = switch (phase) {
      CancelPhase.inTrip => l10n.cancelBodyInTrip,
      CancelPhase.matched => l10n.cancelBodyMatched,
      _ when widget.feeNote != null => null,
      _ when !widget.free => l10n.cancelBodySearching,
      _ when asksReason => l10n.cancelFreeTellWhy,
      _ => l10n.scCancelSearchingSub,
    };
    return CancelSheetFrame(
      key: const ValueKey('cancel-ride-sheet-body'),
      scrollKey: const ValueKey('cancel-ride-sheet-scroll'),
      top: CancelSheetTop(
        title: inTrip ? l10n.endTripHereQ : l10n.cancelRideQ,
        line: line,
        note: widget.feeNote,
        noteKey: const ValueKey('cancel-fee-note'),
      ),
      middle: [
        CancelSheetMiddle(
          box: searching ? _box(l10n) : null,
          reasons: [
            if (asksReason)
              for (final r in CancellationReason.forPhase(
                CancelPhase.searching,
                published: widget.publishedReasons,
              ))
                (r.id, r.tile),
          ],
          selected: _reason,
          onSelect: (code) => setState(() => _reason = code),
        ),
      ],
      buttons: [
        CancelSheetKeep(
          key: const ValueKey('cancel-ride-keep'),
          label: l10n.keepRide,
          onPressed: _busy ? null : () => _close(false),
        ),
        const SizedBox(height: CancelSheetLook.cancelGap),
        CancelSheetWords(
          key: const ValueKey('cancel-ride-confirm'),
          label: inTrip ? l10n.endTripHere : l10n.cancelSheetConfirm,
          busy: _busy,
          busyLabel: inTrip ? l10n.endingTrip : l10n.cancelling,
          onPressed: _confirmWithReason,
        ),
      ],
    );
  }
}
