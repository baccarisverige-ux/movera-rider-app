import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

/// D15-e1: the veil and the declined sheet naming [card].
class HeldDeclined extends HeldBookingStage {
  HeldDeclined(this.card) : choice = Completer<DeclinedChoice>();
  final String card;
  final Completer<DeclinedChoice> choice;
}

/// The timing of the approved video (D15 v2): the veil and spinner at
/// once, the zoom-out and loading line after [toLine], the Confirming
/// sheet after [toSheet].
abstract final class D15Timing {
  static const toLine = Duration(milliseconds: 1150);
  static const toSheet = Duration(milliseconds: 3050);
}

/// The overlay over Set pickup's map (the page's own sheet is hidden while
/// a stage is set). [pinY] is the pin's tip; [onZoomOut] zooms the map out
/// once (D15-b).
class SetPickupBookingOverlay extends StatefulWidget {
  const SetPickupBookingOverlay({
    super.key,
    required this.stage,
    required this.pinY,
    required this.onZoomOut,
  });

  final ValueListenable<HeldBookingStage?> stage;
  final double pinY;
  final VoidCallback onZoomOut;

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
    _shown = stage;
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
            widget.onZoomOut();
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
          const Align(
            alignment: Alignment.bottomCenter,
            child: ConfirmingRideSheet(),
          ),
        if (declined != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: DeclinedSheet(
              card: declined.card,
              onChoice: (choice) {
                if (!declined.choice.isCompleted) {
                  declined.choice.complete(choice);
                }
              },
            ),
          ),
      ],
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
    const grey = Color(0xFFEDEEF0);
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: grey,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    return Material(
      key: const ValueKey('confirming-ride-sheet'),
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E5EA),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                context.l10n.confirmingYourRide,
                style: paymentText(22, weight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFFEEEEEE),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: grey,
                        borderRadius: BorderRadius.circular(12),
                      ),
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
    );
  }
}
