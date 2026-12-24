import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Where the waiting clock is at one instant (owner Q41/Q42).
class WaitingFeeState {
  const WaitingFeeState._({
    required this.freeLeft,
    required this.over,
    required this.fee,
  });

  /// The waiting clock at [now] for a driver waiting since [since], with
  /// [freeWaitMin] free minutes and then [perMin] a minute, counted by the
  /// second as the driver app charges it (rider-r5-1).
  factory WaitingFeeState.at({
    required DateTime since,
    required DateTime now,
    required int freeWaitMin,
    required Money perMin,
    DateTime? freeUntil,
  }) {
    var waited = now.difference(since);
    if (waited.isNegative) waited = Duration.zero;
    final free = freeWait(since, freeWaitMin, freeUntil);
    if (waited < free) {
      return WaitingFeeState._(
        freeLeft: free - waited,
        over: Duration.zero,
        fee: Money(0, perMin.currency),
      );
    }
    final over = waited - free;
    return WaitingFeeState._(
      freeLeft: Duration.zero,
      over: over,
      fee: Money(
        (perMin.amountMinor * over.inSeconds / 60).round(),
        perMin.currency,
      ),
    );
  }

  /// The free wait: up to the projection's `waiting.freeUntil` when the
  /// server says (rider-r4-13), else the zone's [freeWaitMin] minutes.
  static Duration freeWait(
    DateTime since,
    int freeWaitMin,
    DateTime? freeUntil,
  ) {
    if (freeUntil == null) return Duration(minutes: freeWaitMin);
    final free = freeUntil.difference(since);
    return free.isNegative ? Duration.zero : free;
  }

  /// Free waiting still left; zero once the fee runs.
  final Duration freeLeft;

  /// How long past the free wait.
  final Duration over;

  /// The waiting fee so far: [over]'s seconds at the per-minute rate.
  final Money fee;

  bool get charging => freeLeft == Duration.zero;
}

/// "m:ss".
String formatWaitClock(Duration value) {
  final seconds = value.inSeconds;
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$rest';
}

/// The live waiting clock on the Waiting sheet while the driver is at the
/// pickup: the free wait counting down, then (Q42) the paid waiting time
/// counting up. Group 6 decision 4 / contract v0.18.7: the sheet shows the
/// TIME only; the per-minute price and the no-show fee are in the Terms
/// (from the trip's `terms`, never the app's own numbers). The trip's fare
/// shows what is charged.
class WaitingFeeCounter extends StatefulWidget {
  const WaitingFeeCounter({
    super.key,
    required this.since,
    required this.freeWaitMin,
    required this.perMin,
    this.freeUntil,
    this.waitFrom,
    this.pausedSince,
    this.clock,
  });

  /// When the driver's waiting clock started.
  final DateTime since;
  final int freeWaitMin;

  /// The category's waiting fee per minute, in the trip's currency.
  final Money perMin;

  /// When the server ends the free wait (`waiting.freeUntil`), if it says.
  final DateTime? freeUntil;

  /// v0.18.51 §73 (`waiting.waitFrom`): when the waiting clock runs from. A
  /// booked ride whose driver arrived before the pickup time counts down to
  /// it first (−12:00 … −0:01, texts.beforePickup), then the free minutes,
  /// then the paid waiting, as a live ride.
  final DateTime? waitFrom;

  /// The clock's start: [waitFrom]; else, when the server's [freeUntil]
  /// leaves more than the zone's free minutes after [since] (an older
  /// server that already counts a booked ride from its pickup time), the
  /// start that free wait implies (`freeUntil − freeWaitMin`, as the
  /// contract's waitFrom fallback); else [since].
  static DateTime clockStart({
    required DateTime since,
    required int freeWaitMin,
    DateTime? freeUntil,
    DateTime? waitFrom,
  }) {
    if (waitFrom != null) return waitFrom.isAfter(since) ? waitFrom : since;
    if (freeUntil != null) {
      final implied = freeUntil.subtract(Duration(minutes: freeWaitMin));
      if (implied.isAfter(since)) return implied;
    }
    return since;
  }

  /// v0.18.93 (`contract.json#autoArrive`, `waiting.away.since`): the
  /// server stopped the waiting clock here while the driver is away from
  /// the pickup; the clock stands still and says so (texts.riderPaused).
  final DateTime? pausedSince;

  /// Test seam for "now".
  final DateTime Function()? clock;

  static const counterKey = ValueKey('waiting-fee-counter');

  @override
  State<WaitingFeeCounter> createState() => _WaitingFeeCounterState();
}

class _WaitingFeeCounterState extends State<WaitingFeeCounter> {
  Timer? _tick;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pausedSince = widget.pausedSince;
    final wallNow = _now();
    final paused = pausedSince != null && pausedSince.isBefore(wallNow);
    final now = paused ? pausedSince : wallNow;
    final since = WaitingFeeCounter.clockStart(
      since: widget.since,
      freeWaitMin: widget.freeWaitMin,
      freeUntil: widget.freeUntil,
      waitFrom: widget.waitFrom,
    );
    final state = WaitingFeeState.at(
      since: since,
      now: now,
      freeWaitMin: widget.freeWaitMin,
      perMin: widget.perMin,
      freeUntil: widget.freeUntil,
    );
    // The free minutes from the clock's start (a booked driver who came
    // early is not "past the free 27 min").
    final freeMin = WaitingFeeState.freeWait(
      since,
      widget.freeWaitMin,
      widget.freeUntil,
    ).inMinutes;
    final beforePickup = now.isBefore(since);
    final charging = !beforePickup && state.charging;
    // Owner 2026-11-30 ("Now build all", arrived-waiting.png): ONE line,
    // "⏱ Gratis väntetid m:ss" counting down, then "⏱ Väntetid +m:ss ·
    // price/min" counting up; grey while free, green once it counts (no
    // orange). The paused / before-pickup notes stay as a small line.
    const muted = RiderLook.muted;
    const green = Color(0xFF16A34A);
    final title = beforePickup
        ? '−${formatWaitClock(since.difference(now) + const Duration(milliseconds: 999))}'
        : charging
        ? context.l10n.waitRowPaid(
            formatWaitClock(state.over),
            formatMoney(widget.perMin),
          )
        : context.l10n.waitRowFree(formatWaitClock(state.freeLeft));
    final String? detail = paused
        ? context.l10n.waitingPausedDriverAway
        : beforePickup
        ? context.l10n.waitingBeforePickup
        : null;
    // Kept for screen readers: what the charge means ($freeMin free).
    final spoken = charging
        ? context.l10n.waitingTimeOverFree(
            formatWaitClock(state.over),
            '$freeMin',
          )
        : title;
    return Semantics(
      container: true,
      liveRegion: charging,
      label: detail == null ? spoken : '$spoken. $detail',
      child: ExcludeSemantics(
        child: Container(
          key: WaitingFeeCounter.counterKey,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: charging ? const Color(0xFFEAF7EF) : RiderLook.card,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                Icons.timer_outlined,
                size: 18,
                color: charging ? green : muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: waitingText(
                        14,
                        weight: FontWeight.w600,
                        color: charging ? green : RiderLook.pageSubtitle,
                      ),
                    ),
                    if (detail != null)
                      Text(detail, style: waitingText(12, color: muted)),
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
