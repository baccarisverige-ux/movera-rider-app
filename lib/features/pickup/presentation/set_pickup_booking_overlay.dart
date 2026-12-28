import 'dart:async';

import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/price_shimmer.dart';
import 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

export 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart'
    show DeclinedChoice;

/// Payment screens D-4a (owner video D15 v2): what Set pickup shows after
/// Confirm while a card / Apple Pay / Google Pay ride is booked. Null: the
/// page as before (every cash or wallet-only booking).
sealed class HeldBookingStage {
  const HeldBookingStage();
}

/// D15-a → D15-b → D15-d: the veil with the spinner on the pin, the map
/// zooming out with the loading line, then "Confirming your ride".
class HeldConfirming extends HeldBookingStage {
  const HeldConfirming();
}

/// Owner 2026-12-20 ("Payment start at set location" → at Searching): the
/// full-screen Searching look (map zoomed out, "Finding your driver" and the
/// progress line, no cancel / raise / edit) shown at once after Confirm; the
/// Apple / Google Pay sheet, the card hold and the bank check rise over it,
/// then the real Finding your driver replaces it. [HeldConfirming] and
/// [ConfirmingRideSheet] stay in the code, unused (Rule 21).
///
/// Owner 2026-12-21 (L-RIDER-SEARCH-ZOOMOUT): the map first eases out to a
/// wider view around the pickup; [zoomed] completes once that move is done,
/// so the payment sheet only rises after it.
class HeldSearching extends HeldBookingStage {
  const HeldSearching({this.zoomed, this.zoomStarted});
  final Completer<void>? zoomed;

  /// Set when the overlay has started the zoom-out (it shows); when no
  /// overlay shows, nothing waits for a zoom.
  final ValueNotifier<bool>? zoomStarted;

  void markZoomed() {
    final done = zoomed;
    if (done != null && !done.isCompleted) done.complete();
  }
}

/// D15-e1: the veil and the declined sheet naming [card]; over the
/// Searching look when [overSearching].
class HeldDeclined extends HeldBookingStage {
  HeldDeclined(this.card, {this.overSearching = false})
    : choice = Completer<DeclinedChoice>();
  final String card;
  final bool overSearching;
  final Completer<DeclinedChoice> choice;
}

/// The zoom Set pickup opens with.
abstract final class SetPickupZoom {
  static const opened = 16.2;

  /// The new look (owner's picture 2026-12-23): close enough to see the
  /// streets and the houses. An airport keeps [opened].
  static const near = 17.7;

  /// A phone's map opens at [opened] and comes to [near] after this: at
  /// 17.7 a new map had no streets yet (owner's iPhone, 2026-12-23), while
  /// those of 16.2 are in the phone from the screen before.
  static const closerAfter = Duration(milliseconds: 900);
  static const closerIn = Duration(milliseconds: 700);
}

/// The timing of the approved video (D15 v2): the veil and spinner at
/// once, the zoom-out and loading line after [toLine], the Confirming
/// sheet after [toSheet].
abstract final class D15Timing {
  static const toLine = Duration(milliseconds: 1150);
  static const toSheet = Duration(milliseconds: 3050);

  /// D15-b: the zoom-out while "Confirming your ride".
  static const confirmZoomBy = -1.5;

  /// Owner 2026-12-21: the Searching zoom-out (still on the pickup) before
  /// any payment sheet. Owner 2026-12-23 ("Zoom out more before showing the
  /// Apple Pay"): three levels, it was two.
  static const searchZoomBy = -3.0;

  /// Where it ends at the latest, also when the rider had come closer: one
  /// level wider than it ended before from the zoom Set pickup opens with.
  static const searchZoomEnd = SetPickupZoom.opened + searchZoomBy;

  /// The camera move's length; the sheet waits for it.
  static const searchZoom = Duration(milliseconds: 650);

  /// The sheet never waits longer than this for the zoom-out (map not
  /// ready, camera call stuck).
  static const searchZoomMaxWait = Duration(milliseconds: 900);
}

/// The overlay over Set pickup's map (the page's own sheet is hidden while
/// a stage is set). [pinY] is the pin's tip; [onZoomOut] zooms the map out
/// once (D15-b) by the given zoom levels and completes when the move is done.
class SetPickupBookingOverlay extends StatefulWidget {
  const SetPickupBookingOverlay({
    super.key,
    required this.stage,
    required this.pinY,
    this.covers,
    required this.onZoomOut,
  });

  final ValueListenable<HeldBookingStage?> stage;
  final double pinY;

  /// Point 18: the panels here stand over the map's lower edge.
  final MapCovers? covers;
  final FutureOr<void> Function(double by) onZoomOut;

  @override
  State<SetPickupBookingOverlay> createState() =>
      _SetPickupBookingOverlayState();
}

enum _Phase { spinner, line, sheet }

class _SetPickupBookingOverlayState extends State<SetPickupBookingOverlay> {
  _Phase _phase = _Phase.spinner;
  final List<Timer> _timers = [];
  HeldBookingStage? _shown;

  @override
  void initState() {
    super.initState();
    widget.stage.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    widget.stage.removeListener(_changed);
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  void _changed() {
    final stage = widget.stage.value;
    if (identical(stage, _shown)) return;
    final wasConfirming = _shown is HeldConfirming;
    final wasSearching = _shown is HeldSearching;
    _shown = stage;
    if (stage is HeldSearching && !wasSearching) {
      stage.zoomStarted?.value = true;
      Future<void>.sync(
        () => widget.onZoomOut(D15Timing.searchZoomBy),
      ).catchError((Object _) {}).whenComplete(stage.markZoomed);
    }
    if (stage is HeldConfirming && !wasConfirming) {
      _phase = _Phase.spinner;
      for (final t in _timers) {
        t.cancel();
      }
      _timers
        ..clear()
        ..add(
          Timer(D15Timing.toLine, () {
            if (!mounted) return;
            setState(() => _phase = _Phase.line);
            widget.onZoomOut(D15Timing.confirmZoomBy);
          }),
        )
        ..add(
          Timer(D15Timing.toSheet, () {
            if (mounted) setState(() => _phase = _Phase.sheet);
          }),
        );
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final stage = _shown;
    if (stage == null) return const SizedBox.shrink();
    final declined = stage is HeldDeclined ? stage : null;
    if (stage is HeldSearching || (declined?.overSearching ?? false)) {
      return _searching(declined);
    }
    final veil = declined != null || _phase != _Phase.sheet;
    return Stack(
      key: const ValueKey('d15-overlay'),
      children: [
        // The map below can no longer be moved or tapped.
        Positioned.fill(
          child: AbsorbPointer(
            child: AnimatedOpacity(
              key: const ValueKey('d15-veil'),
              duration: const Duration(milliseconds: 400),
              opacity: veil ? 1 : 0,
              child: const ColoredBox(color: Color(0x73111111)),
            ),
          ),
        ),
        if (declined == null && _phase == _Phase.spinner)
          Positioned(
            top: widget.pinY - 20,
            left: 0,
            right: 0,
            child: const Center(
              child: SizedBox(
                key: ValueKey('d15-spinner'),
                width: 40,
                height: 40,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.white,
                  backgroundColor: Color(0x40FFFFFF),
                ),
              ),
            ),
          ),
        if (declined == null && _phase == _Phase.line)
          Positioned(
            top: widget.pinY + 40,
            left: 0,
            right: 0,
            child: const Center(child: _LoadingLine()),
          ),
        if (declined == null && _phase == _Phase.sheet)
          Align(
            alignment: Alignment.bottomCenter,
            child: _cover(const ConfirmingRideSheet()),
          ),
        if (declined != null) _declinedSheet(declined),
      ],
    );
  }

  Widget _declinedSheet(HeldDeclined declined) => Align(
    alignment: Alignment.bottomCenter,
    child: _cover(
      DeclinedSheet(
        card: declined.card,
        onChoice: (choice) {
          if (!declined.choice.isCompleted) declined.choice.complete(choice);
        },
      ),
    ),
  );

  Widget _cover(Widget panel) {
    final covers = widget.covers;
    return covers == null ? panel : MapCover(covers: covers, child: panel);
  }

  /// The Searching look over the zoomed-out map; the declined sheet over it
  /// when the payment failed.
  Widget _searching(HeldDeclined? declined) => Stack(
    key: const ValueKey('held-searching'),
    children: [
      const Positioned.fill(child: AbsorbPointer(child: SizedBox.expand())),
      Align(
        alignment: Alignment.bottomCenter,
        child: _cover(const HeldSearchingPanel()),
      ),
      if (declined != null) ...[
        const Positioned.fill(
          child: AbsorbPointer(child: ColoredBox(color: Color(0x73111111))),
        ),
        _declinedSheet(declined),
      ],
    ],
  );
}

/// The Searching panel's look (headline and progress line, as
/// FindingDrivers shows it) with no cancel, raise or edit controls.
class HeldSearchingPanel extends StatefulWidget {
  const HeldSearchingPanel({super.key});

  @override
  State<HeldSearchingPanel> createState() => _HeldSearchingPanelState();
}

class _HeldSearchingPanelState extends State<HeldSearchingPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 90),
  )..forward();

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The ground of the sheet that follows it (the search).
    return DecoratedBox(
      key: const ValueKey('held-searching-panel'),
      decoration: riderSheetGround(),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: RiderLook.handle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    context.l10n.findingDriver,
                    style: moveraFont(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: RiderLook.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: _run,
                  builder: (context, _) =>
                      SearchProgressLine(value: 0.08 + 0.78 * _run.value),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// D15-b: the short loading line under the pin.
class _LoadingLine extends StatefulWidget {
  const _LoadingLine();

  @override
  State<_LoadingLine> createState() => _LoadingLineState();
}

class _LoadingLineState extends State<_LoadingLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('d15-line'),
      width: 78,
      height: 4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: AnimatedBuilder(
          animation: _run,
          builder: (context, _) => Stack(
            children: [
              const Positioned.fill(
                child: ColoredBox(color: Color(0x59FFFFFF)),
              ),
              Positioned(
                left: -34 + 112 * _run.value,
                top: 0,
                bottom: 0,
                width: 34,
                child: const ColoredBox(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// D15-d: "Confirming your ride" with one placeholder row while the booking
/// is sent.
class ConfirmingRideSheet extends StatelessWidget {
  const ConfirmingRideSheet({super.key});

  @override
  Widget build(BuildContext context) {
    // D15 video v2: the row shimmers (the app's PriceShimmer; still with
    // reduce motion on).
    Widget bar(double width, double height) => PriceShimmer(
      width: width,
      height: height,
      color: RiderPlain.bar,
      light: RiderPlain.barLight,
    );
    return Material(
      key: const ValueKey('confirming-ride-sheet'),
      color: Colors.white,
      borderRadius: RiderPlain.top,
      child: RiderSheetGround(
        radius: 26,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RiderSheetLine(below: 18),
                Text(
                  context.l10n.confirmingYourRide,
                  style: paymentText(
                    22,
                    weight: FontWeight.w600,
                    color: RiderLook.ink,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(17.2),
                  decoration: BoxDecoration(
                    color: RiderLook.card,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      PriceShimmer(
                        width: 44,
                        height: 44,
                        borderRadius: BorderRadius.circular(13),
                        color: RiderPlain.bar,
                        light: RiderPlain.barLight,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FractionallySizedBox(
                              widthFactor: 0.7,
                              child: bar(double.infinity, 14),
                            ),
                            const SizedBox(height: 10),
                            FractionallySizedBox(
                              widthFactor: 0.45,
                              child: bar(double.infinity, 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
