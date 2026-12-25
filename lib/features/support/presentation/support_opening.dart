import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// How a conversation with support begins (owner 2026-12-25, the approved
/// film get-help-ride-3.mp4). Its times are the film's, in seconds.

/// A clock that counts seconds from 0 to [end]. It keeps its pace when the
/// phone asks for less motion: the order stays, only the movement goes.
AnimationController supportClock(TickerProvider vsync, double end) =>
    AnimationController(
      vsync: vsync,
      upperBound: end,
      duration: Duration(milliseconds: (end * 1000).round()),
      animationBehavior: AnimationBehavior.preserve,
    );

double _part(double x) => x.clamp(0.0, 1.0);

/// Fast first, then slow.
double supportEase(double x) => 1 - math.pow(1 - _part(x), 3).toDouble();

/// Slow, fast, slow.
double supportGlide(double x) {
  final p = _part(x);
  return p * p * (3 - 2 * p);
}

/// A little too far, then back.
double supportSpring(double x) {
  final left = _part(x) - 1;
  return 1 + 2.2 * left * left * left + 1.2 * left * left;
}

/// Comes up at [at]. Without a [clock] it is simply there.
class SupportPop extends StatelessWidget {
  const SupportPop({
    super.key,
    required this.clock,
    required this.at,
    required this.child,
    this.length = .45,
    this.origin = Alignment.topLeft,
    this.scales = true,
  });

  final Animation<double>? clock;
  final double at;
  final double length;
  final Alignment origin;
  final bool scales;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final time = clock;
    if (time == null) return child;
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: time,
      child: child,
      builder: (context, child) {
        final x = (time.value - at) / length;
        return IgnorePointer(
          ignoring: x <= 0,
          child: Opacity(
            opacity: still ? (x > 0 ? 1 : 0) : _part(x * 2.5),
            child: Transform.translate(
              offset: Offset(0, still ? 0 : (1 - supportEase(x)) * 11),
              child: Transform.scale(
                scale: still || !scales ? 1 : .88 + .12 * supportSpring(x),
                alignment: origin,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Movera's side: the car picture, three dots for a moment ([dotsAt] to
/// [bubbleAt]), then the bubble. The place is taken from the start, so
/// nothing moves when it comes.
class SupportMoveraRow extends StatelessWidget {
  const SupportMoveraRow({
    super.key,
    required this.text,
    this.below,
    this.clock,
    this.pictureAt = 0,
    this.dotsAt,
    this.bubbleAt = 0,
    this.bubbleKey,
  });

  final String text;
  final String? below;

  /// Null: everything is there.
  final Animation<double>? clock;
  final double pictureAt;
  final double? dotsAt;
  final double bubbleAt;
  final Key? bubbleKey;

  static const _picture = 104 / 3;

  @override
  Widget build(BuildContext context) {
    final time = clock;
    final from = dotsAt;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SupportPop(
          clock: time,
          at: pictureAt,
          length: .4,
          origin: Alignment.center,
          child: const ExcludeSemantics(
            child: DecoratedBox(
              key: ValueKey('support-movera-picture'),
              decoration: BoxDecoration(
                color: RiderLook.card,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: _picture,
                child: Center(
                  child: RiderStickerIcon(RiderSticker.carHeadset, size: 28),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              SupportPop(
                clock: time,
                at: bubbleAt,
                child: Semantics(
                  container: true,
                  liveRegion: time != null,
                  child: SupportBubble(
                    key: bubbleKey,
                    text: text,
                    mine: false,
                    below: below,
                    opening: true,
                  ),
                ),
              ),
              if (time != null && from != null)
                AnimatedBuilder(
                  animation: time,
                  builder: (context, dots) =>
                      time.value > from && time.value < bubbleAt
                      ? dots!
                      : const SizedBox.shrink(),
                  child: SupportPop(
                    clock: time,
                    at: from,
                    length: .35,
                    child: _Dots(clock: time, end: bubbleAt - .08),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Three dots: Movera writes. They fade at [end].
class _Dots extends StatelessWidget {
  const _Dots({required this.clock, required this.end});

  final Animation<double> clock;
  final double end;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) => Opacity(
          opacity: still ? 1 : 1 - _part((clock.value - end) / .12),
          child: Container(
            key: const ValueKey('support-typing'),
            height: SupportMoveraRow._picture,
            padding: const EdgeInsets.symmetric(horizontal: 40 / 3),
            decoration: const BoxDecoration(
              color: RiderLook.card,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(17.3),
                bottomLeft: Radius.circular(17.3),
                bottomRight: Radius.circular(17.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 14 / 3),
                  _dot(still ? 0 : math.max(0, _wave(i))),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _wave(int i) => math.sin(clock.value * 7 - i * .8);

  Widget _dot(double up) => Transform.translate(
    offset: Offset(0, -3 * up),
    child: Opacity(
      opacity: .5 + .5 * up,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFF8A8F99),
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(dimension: 6),
      ),
    ),
  );
}

/// What stands above the messages of a conversation that began on another
/// page: the page goes on, and nothing the rider saw goes away. The server
/// does not have it, so a chat opened later is without it.
class SupportOpening {
  const SupportOpening({
    required this.title,
    required this.hint,
    required this.top,
  });

  /// The page's title and the field's words stay too.
  final String title;
  final String hint;

  /// In place of the conversation's own card.
  final Widget top;
}
