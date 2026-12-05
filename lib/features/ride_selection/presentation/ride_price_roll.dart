import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/widgets/price_shimmer.dart';
import 'package:movera_rider/shared/widgets/rolling_digits.dart';

/// Rider job 7 idea 1 (owner "A shimmer + roll", Fable 2026-12-04): the
/// price on a Choose-your-ride tile. Presentation only: it shows what the
/// screen hands it and decides nothing about the fare.
///
/// * No server price and the ride is being priced: a grey shimmer pill as
///   wide as the price will be (never the list price first).
/// * A server price: its digits roll in; later, only changed digits roll.
/// * A server price while a new round prices the ride: the old price stays
///   for [fadeDelay]; a round that takes longer fades it into the shimmer.
/// * No server price and nothing on its way (failed, retry waiting, no
///   server): [fallbackText], today's end state, by a crossfade. A shimmer
///   never stays: before the first round ends it holds at most [firstCap].
class RidePriceRoll extends StatefulWidget {
  const RidePriceRoll({
    super.key,
    required this.serverText,
    required this.quoting,
    this.stillQuoting,
    this.failed = false,
    required this.fallbackText,
    required this.widthText,
    required this.style,
  });

  /// The server's price, formatted; null while there is none.
  final String? serverText;

  /// The ride is being priced by the current round.
  final bool quoting;

  /// Asked when [fadeDelay] has passed: whether the ride is still being
  /// priced (its answer may have landed before the screen rebuilt). Null
  /// means [quoting] as built.
  final bool Function()? stillQuoting;

  /// The price failed and nothing is on its way: no shimmer at all.
  final bool failed;

  /// What the tile shows today when there is no server price.
  final String fallbackText;

  /// A text as wide as the price will be (sizes the shimmer).
  final String widthText;
  final TextStyle style;

  static const Duration fadeDelay = Duration(milliseconds: 150);
  static const Duration fade = Duration(milliseconds: 180);
  static const Duration firstCap = Duration(seconds: 5);

  /// Builds so far (tests check a round start costs one rebuild).
  @visibleForTesting
  static int debugBuilds = 0;

  @override
  State<RidePriceRoll> createState() => _RidePriceRollState();
}

enum _Show { digits, shimmer, fallback }

class _RidePriceRollState extends State<RidePriceRoll> {
  String? _digits;
  bool _awaitingFirst = false;
  bool _faded = false;
  bool _digitsFadingOut = false;
  Timer? _fadeTimer;
  Timer? _firstCapTimer;

  @override
  void initState() {
    super.initState();
    _digits = widget.serverText;
    if (widget.serverText == null && !widget.failed) {
      _awaitingFirst = true;
      _firstCapTimer = Timer(RidePriceRoll.firstCap, () {
        if (mounted) setState(() => _awaitingFirst = false);
      });
    } else if (widget.quoting) {
      _startFadeTimer();
    }
  }

  void _startFadeTimer() {
    _fadeTimer?.cancel();
    _fadeTimer = Timer(RidePriceRoll.fadeDelay, () {
      if (!mounted || !widget.quoting) return;
      if (!(widget.stillQuoting?.call() ?? true)) return;
      setState(() {
        _faded = true;
        _digitsFadingOut = true;
      });
    });
  }

  @override
  void didUpdateWidget(RidePriceRoll old) {
    super.didUpdateWidget(old);
    final before = _show;
    if (widget.serverText != null) {
      _digits = widget.serverText;
      _awaitingFirst = false;
    }
    if ((old.quoting && !widget.quoting) || widget.failed) {
      _awaitingFirst = false;
    }
    if (!widget.quoting) {
      _fadeTimer?.cancel();
      _faded = false;
    } else if (!old.quoting && widget.serverText != null) {
      _startFadeTimer();
    }
    if (before == _Show.digits && _show != _Show.digits) {
      _digitsFadingOut = true;
    }
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _firstCapTimer?.cancel();
    super.dispose();
  }

  _Show get _show {
    if (widget.serverText != null) {
      return _faded ? _Show.shimmer : _Show.digits;
    }
    if (widget.failed) return _Show.fallback;
    if (widget.quoting || _awaitingFirst) return _Show.shimmer;
    return _Show.fallback;
  }

  /// As a Text widget draws it: the inherited style merged in, so the
  /// measured height is the height a plain Text of the price has.
  TextStyle get _tabular => DefaultTextStyle.of(context).style
      .merge(widget.style)
      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  TextHeightBehavior? get _heightBehavior =>
      DefaultTextStyle.of(context).textHeightBehavior ??
      DefaultTextHeightBehavior.maybeOf(context);

  Size _measure(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _tabular),
      textDirection: TextDirection.ltr,
      textHeightBehavior: _heightBehavior,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  @override
  Widget build(BuildContext context) {
    RidePriceRoll.debugBuilds++;
    final show = _show;
    final fade = MoveraMotion.of(context, RidePriceRoll.fade);
    final size = _measure(widget.widthText);
    final digits = _digits;
    return SizedBox(
      height: size.height,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          if (digits != null)
            Visibility(
              visible: show == _Show.digits || _digitsFadingOut,
              maintainState: true,
              maintainAnimation: true,
              child: AnimatedOpacity(
                opacity: show == _Show.digits ? 1 : 0,
                duration: show == _Show.digits ? Duration.zero : fade,
                onEnd: () {
                  if (mounted && _digitsFadingOut) {
                    setState(() => _digitsFadingOut = false);
                  }
                },
                child: RollingDigits(text: digits, style: widget.style),
              ),
            ),
          if (show == _Show.shimmer)
            _FadeIn(
              key: const ValueKey('ride-price-shimmer'),
              duration: fade,
              child: PriceShimmer(width: size.width, height: size.height * 0.8),
            ),
          if (show == _Show.fallback)
            _FadeIn(
              key: const ValueKey('ride-price-fallback'),
              duration: fade,
              child: Text(
                widget.fallbackText,
                style: widget.style,
                maxLines: 1,
                softWrap: false,
              ),
            ),
        ],
      ),
    );
  }
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({super.key, required this.duration, required this.child});

  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: duration,
    builder: (context, value, child) => Opacity(opacity: value, child: child),
    child: child,
  );
}
