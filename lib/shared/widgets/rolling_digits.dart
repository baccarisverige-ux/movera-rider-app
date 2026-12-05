import 'dart:math' as math;
import 'dart:ui' show FontFeature, lerpDouble;

import 'package:flutter/material.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';

/// Rider job 7 idea 1 (owner "A shimmer + roll", mockup 2026-12-04 §1): a
/// price whose digits roll in from below, right digit first, in 420 ms
/// ease-out, with fixed-width figures so nothing shifts. Only the
/// characters that change move; the rest stands still. A new value while
/// rolling retargets from what is on screen and ends on the same clock.
/// With reduce motion on it is a plain crossfade.
///
/// Screen readers read [text] (the final value) from the first frame.
/// The height never changes.
class RollingDigits extends StatefulWidget {
  const RollingDigits({
    super.key,
    required this.text,
    required this.style,
    this.rollIn = true,
  });

  final String text;
  final TextStyle style;

  /// Whether the first value rolls in (a price does; the ETA pill shows its
  /// first value still and rolls only on a change).
  final bool rollIn;

  static const Duration duration = Duration(milliseconds: 420);
  static const Duration crossfade = Duration(milliseconds: 180);

  @override
  State<RollingDigits> createState() => _RollingDigitsState();
}

/// One character place while a roll runs (index 0 is the rightmost).
/// [from] rolls up and out while [to] rolls in from below; an empty string
/// is "no character here".
class RollingDigitSlot extends StatelessWidget {
  const RollingDigitSlot({
    super.key,
    required this.from,
    required this.to,
    required this.progress,
    required this.width,
    required this.height,
    required this.style,
  });

  final String from;
  final String to;
  final double progress;
  final double width;
  final double height;
  final TextStyle style;

  bool get moving => from != to;

  @override
  Widget build(BuildContext context) {
    if (!moving) {
      return SizedBox(
        width: width,
        height: height,
        child: Text(to, style: style, maxLines: 1, softWrap: false),
      );
    }
    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (from.isNotEmpty)
              Positioned(
                right: 0,
                top: -progress * height,
                child: Text(from, style: style, maxLines: 1, softWrap: false),
              ),
            if (to.isNotEmpty)
              Positioned(
                right: 0,
                top: (1 - progress) * height,
                child: Text(to, style: style, maxLines: 1, softWrap: false),
              ),
          ],
        ),
      ),
    );
  }
}

class _RollingDigitsState extends State<RollingDigits>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: RollingDigits.duration,
  )..addListener(_tick);

  /// The roll in progress: per place from the right, from and to.
  List<String> _from = const [];
  List<String> _to = const [];

  /// Controller value the current plan started at (0 unless retargeted).
  double _start = 0;

  /// The first value: places keep their final width while rolling in.
  bool _first = true;
  bool _planned = false;

  final Map<String, double> _widths = {};
  double? _height;
  TextStyle? _measuredStyle;

  /// As a Text widget draws it: the inherited style merged in, so the
  /// measured height is the height a plain Text of the price has.
  TextStyle get _style => DefaultTextStyle.of(context).style
      .merge(widget.style)
      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  TextHeightBehavior? get _heightBehavior =>
      DefaultTextStyle.of(context).textHeightBehavior ??
      DefaultTextHeightBehavior.maybeOf(context);

  static const _stagger = 0.06;
  static const _maxStagger = 0.3;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_planned) return;
    _planned = true;
    if (MoveraMotion.reduced(context) || !widget.rollIn) return;
    // The first value: the digits roll in, the currency and spaces stand.
    final to = _places(widget.text);
    _plan([for (final c in to) _isDigit(c) ? '' : c], to);
    _first = true;
    _roll.forward(from: 0);
  }

  @override
  void didUpdateWidget(RollingDigits old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    if (MoveraMotion.reduced(context)) {
      _roll.stop();
      _roll.value = 0;
      return;
    }
    final rolling = _roll.isAnimating;
    final on = rolling ? _visible() : _places(old.text);
    _first = _first && rolling;
    _plan(on, _places(widget.text));
    if (rolling && _roll.value < 1) {
      // Retarget: carry on to the same end, from what is on screen.
      _start = _roll.value;
      _roll.forward();
    } else {
      _start = 0;
      _roll.forward(from: 0);
    }
  }

  void _tick() => setState(() {});

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  static bool _isDigit(String c) =>
      c.length == 1 && c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;

  static List<String> _places(String text) {
    final chars = text.characters.toList();
    return chars.reversed.toList();
  }

  void _plan(List<String> from, List<String> to) {
    final n = math.max(from.length, to.length);
    _from = [for (var i = 0; i < n; i++) i < from.length ? from[i] : ''];
    _to = [for (var i = 0; i < n; i++) i < to.length ? to[i] : ''];
  }

  double _progress(int place) {
    final span = 1 - _start;
    final local = span <= 0 ? 1.0 : ((_roll.value - _start) / span);
    final delay = math.min(place * _stagger, _maxStagger);
    final t = ((local.clamp(0.0, 1.0) - delay) / (1 - delay)).clamp(0.0, 1.0);
    return Curves.easeOutCubic.transform(t);
  }

  /// What each place shows right now (the dominant character).
  List<String> _visible() => [
    for (var i = 0; i < _to.length; i++)
      if ((_progress(i) < 0.5 ? _from[i] : _to[i]).isNotEmpty)
        _progress(i) < 0.5 ? _from[i] : _to[i],
  ];

  void _measure() {
    final style = _style;
    if (_measuredStyle == style && _height != null) return;
    _measuredStyle = style;
    _widths.clear();
    final painter = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textHeightBehavior: _heightBehavior,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    _height = painter.height;
    painter.dispose();
  }

  double _widthOf(String char) {
    if (char.isEmpty) return 0;
    return _widths.putIfAbsent(char, () {
      final painter = TextPainter(
        text: TextSpan(text: char, style: _style),
        textDirection: TextDirection.ltr,
        textHeightBehavior: _heightBehavior,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    });
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    final height = _height!;
    final style = _style;
    Widget child;
    if (MoveraMotion.reduced(context)) {
      child = AnimatedSwitcher(
        duration: RollingDigits.crossfade,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerRight,
          children: [...previous, ?current],
        ),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: Text(
          widget.text,
          key: ValueKey(widget.text),
          style: style,
          maxLines: 1,
          softWrap: false,
        ),
      );
    } else if (!_roll.isAnimating) {
      child = Text(widget.text, style: style, maxLines: 1, softWrap: false);
    } else {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = _to.length - 1; i >= 0; i--)
            RollingDigitSlot(
              from: _from[i],
              to: _to[i],
              progress: _progress(i),
              height: height,
              style: style,
              width: _first
                  ? _widthOf(_to[i])
                  : lerpDouble(
                      _widthOf(_from[i]),
                      _widthOf(_to[i]),
                      _progress(i),
                    )!,
            ),
        ],
      );
    }
    return Semantics(
      container: true,
      label: widget.text,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: ClipRect(child: child),
        ),
      ),
    );
  }
}
