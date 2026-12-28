import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The searching cards (contract v0.18.192 `contract.json#searchingSheet`):
/// ONE card in place, the next one slightly behind (14 px lower, 94 %,
/// dimmed), page dots in a row under the cards.
///
/// Owner 2026-12-03 ("Yes, build it" on the video's "New" side, then
/// LEFT/RIGHT): the card follows a horizontal finger 1:1 and a ~350 ms
/// spring finishes the change (or springs back after a short drag; no
/// bounce with reduce motion). The old card slides sideways ~35 % of its
/// width, shrinks 6 % and fades out between 55 % and 85 %; no blur, no tilt,
/// no extra dimmed card; the shadow only on the front card. The stack is
/// clipped at its TOP only, so nothing covers the content above while the
/// shadow stays soft. Only a mostly-horizontal drag is taken: a vertical or
/// mostly-vertical drag always moves the bottom sheet. Auto-advance every
/// [autoAdvanceSeconds] for ONE round, then it stops on the first card; any
/// touch stops it.
class SearchingCardStack extends StatefulWidget {
  const SearchingCardStack({
    super.key,
    required this.cards,
    required this.lang,
    required this.onAction,
    this.autoAdvanceSeconds = 10,
    this.cardHeight = 360,
    this.swipeBlocked,
    this.row = false,
  });

  /// The driver sheet (owner 2026-12-25): the cards stand side by side and
  /// slide with the finger, instead of one behind the other.
  final bool row;

  static const _rowGap = 10.0;

  /// The height of the cards in a [row] of [width]: the picture whole, and
  /// room for the longest words under it.
  static double rowHeight(
    BuildContext context,
    List<SearchingCardSettings> cards,
    String lang,
    double width,
  ) {
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1);
    // As the texts themselves are laid out.
    final around = DefaultTextStyle.of(context).style;
    double high(String text, TextStyle style, int lines) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: around.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: lines,
      )..layout(maxWidth: width - 40);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var words = 0.0;
    for (final card in cards) {
      words = max(
        words,
        high(card.titleIn(lang), _titleStyle, 1) +
            high(card.textIn(lang), _textStyle, 2),
      );
    }
    return (width * 406 / 846 + 14 + words + 4 + 6 + 48 + 3).ceilToDouble();
  }

  static final _titleStyle = moveraFont(
    fontSize: 21.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -.5,
    color: RiderLook.ink,
  );
  static final _textStyle = moveraFont(
    fontSize: 14.5,
    letterSpacing: -.15,
    height: 1.4,
    color: RiderLook.sheetSubtitle,
  );

  /// True while something else (the Filbyte game round) captures horizontal
  /// drags: the cards then do not swipe and do not join the gesture arena.
  /// Null = never blocked.
  final ValueListenable<bool>? swipeBlocked;

  final List<SearchingCardSettings> cards;
  final String lang;
  final ValueChanged<String> onAction;

  /// 0 = no auto-advance.
  final int autoAdvanceSeconds;
  final double cardHeight;

  static final builtInImages = <String, String>{
    'safety': 'assets/images/searching/card_safety.svg',
    'payment': 'assets/images/searching/card_payment.svg',
    'places': 'assets/images/searching/card_places.svg',
    'game': 'assets/images/searching/card_game.svg',
  };

  @override
  State<SearchingCardStack> createState() => SearchingCardStackState();
}

class SearchingCardStackState extends State<SearchingCardStack>
    with SingleTickerProviderStateMixin {
  /// The change progress: 0 = at rest, 1 = the next card in place. Driven
  /// by the finger, then by a spring.
  late final AnimationController _t = AnimationController.unbounded(
    vsync: this,
  );

  /// The spring (~350 ms, a little bounce).
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: 0.78,
  );

  /// Reduce motion: critically damped, no bounce past the card.
  static final _calm = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 420,
    ratio: 1,
  );
  int _index = 0;
  int _dir = 1;
  Timer? _auto;
  int _autoSteps = 0;
  double _drag = 0;
  bool _dragging = false;
  double _target = 0;

  /// The card in place (tests and screenshots).
  int get index => _index;
  bool get autoRunning => _auto != null;

  /// Owner 2026-12-03 (Movera Race in the game card): the change progress
  /// (0 = the front card at rest). Listen to follow the front card.
  Animation<double> get motion => _t;

  /// True when no change runs and no finger drags: [index] is the card
  /// fully in place.
  bool get atRest => !_t.isAnimating && !_dragging && _t.value == 0;

  @override
  void initState() {
    super.initState();
    _t.addStatusListener((s) {
      if (s != AnimationStatus.completed || _dragging) return;
      setState(() {
        if (_target == 1) _index = _wrap(_index + _dir);
        _target = 0;
        _t.value = 0;
      });
    });
    widget.swipeBlocked?.addListener(_onBlocked);
    _startAuto();
  }

  bool get _blocked => widget.swipeBlocked?.value ?? false;

  void _onBlocked() {
    if (!mounted) return;
    if (_blocked && _dragging) {
      _dragging = false;
      _springTo(0, 0);
    }
    setState(() {});
  }

  void _startAuto() {
    final n = widget.cards.length;
    if (widget.autoAdvanceSeconds <= 0 || n < 2) return;
    _auto = Timer.periodic(Duration(seconds: widget.autoAdvanceSeconds), (_) {
      if (!mounted || _blocked) return;
      _autoSteps++;
      // One round: each card once, the last step comes back to the first.
      if (_autoSteps >= n) stopAuto();
      go(1);
    });
  }

  void stopAuto() {
    _auto?.cancel();
    _auto = null;
  }

  int _wrap(int i) {
    final n = widget.cards.length;
    return n == 0 ? 0 : ((i % n) + n) % n;
  }

  /// Changes the card: +1 next (from the right), -1 previous.
  void go(int dir) {
    if (widget.cards.length < 2 || _t.isAnimating || _dragging) return;
    if (_blocked) return;
    _dir = dir;
    _t.value = 0;
    _springTo(1, 0);
  }

  void _springTo(double target, double velocity) {
    _target = target;
    // Reduce motion: the fling speed is dropped, so the calm spring never
    // overshoots the place however fast the finger leaves.
    final reduced = MoveraMotion.reduced(context);
    _t.animateWith(
      SpringSimulation(
        reduced ? _calm : _spring,
        _t.value,
        target,
        reduced ? 0 : velocity,
        tolerance: const Tolerance(distance: 0.002, velocity: 0.05),
      ),
    );
  }

  /// The distance (px) the finger moves for a full change.
  double get _travel {
    final width = _width > 0 ? _width : widget.cardHeight;
    return widget.row ? width + SearchingCardStack._rowGap : 0.35 * width;
  }

  double _width = 0;

  void _onDragStart(DragStartDetails _) {
    if (widget.cards.length < 2) return;
    // Catching a card mid-spring: continue from where it is.
    final p = _t.value;
    _t.stop();
    if (_target == 1 && p >= 1) {
      _index = _wrap(_index + _dir);
      _t.value = 0;
    }
    _dragging = true;
    _target = 0;
    _drag = -_dir * _t.value * _travel;
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragging) return;
    _drag += d.delta.dx;
    if (_drag != 0) _dir = _drag < 0 ? 1 : -1;
    _t.value = (_drag.abs() / _travel).clamp(0.0, 1.08);
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final v = d.primaryVelocity ?? 0;
    // Progress per second along the change direction.
    final pv = -_dir * v / _travel;
    final go = _drag.abs() > 40 || (v.abs() > 300 && (v < 0) == (_dir > 0));
    final back = v.abs() > 300 && (v < 0) != (_dir > 0);
    _springTo(go && !back ? 1 : 0, pv);
  }

  /// Screenshots only: freezes the 3D change at [value] (0-1).
  @visibleForTesting
  void showTransition(double value, {int dir = 1}) {
    stopAuto();
    _dir = dir;
    _t.value = value;
  }

  @override
  void didUpdateWidget(covariant SearchingCardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.swipeBlocked != widget.swipeBlocked) {
      oldWidget.swipeBlocked?.removeListener(_onBlocked);
      widget.swipeBlocked?.addListener(_onBlocked);
    }
    if (_index >= widget.cards.length) _index = 0;
  }

  @override
  void dispose() {
    _auto?.cancel();
    widget.swipeBlocked?.removeListener(_onBlocked);
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    if (cards.isEmpty) return const SizedBox.shrink();
    final h = widget.cardHeight;
    return Listener(
      onPointerDown: (_) => stopAuto(),
      child: RawGestureDetector(
        key: const ValueKey('searching-card-stack'),
        behavior: HitTestBehavior.opaque,
        // Owner 2026-12-03: LEFT/RIGHT only. The recognizer claims a drag
        // only when it is mostly horizontal at the slop, else it steps aside
        // so the bottom sheet takes every vertical or mostly-vertical drag.
        // Blocked (game round): no recognizer at all.
        gestures: _blocked
            ? const {}
            : {
                _HorizontalOnlyDrag:
                    GestureRecognizerFactoryWithHandlers<_HorizontalOnlyDrag>(
                      _HorizontalOnlyDrag.new,
                      (r) => r
                        // From the finger-down point: the card tracks the
                        // whole move 1:1.
                        ..dragStartBehavior = DragStartBehavior.down
                        ..onStart = _onDragStart
                        ..onUpdate = _onDragUpdate
                        ..onEnd = _onDragEnd
                        ..onCancel = () {
                          if (!_dragging) return;
                          _dragging = false;
                          _springTo(0, 0);
                        },
                    ),
              },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: widget.row ? h + 6 : h + 16,
              child: LayoutBuilder(
                builder: (context, c) {
                  _width = c.maxWidth;
                  return AnimatedBuilder(
                    animation: _t,
                    builder: (context, _) => _layers(h),
                  );
                },
              ),
            ),
            // The page dots: a row under the cards.
            Center(child: _dots()),
          ],
        ),
      ),
    );
  }

  Widget _layers(double h) {
    final n = widget.cards.length;
    final t = _t.value;
    if (widget.row) return _row(h, t);
    final current = widget.cards[_index];
    final incoming = widget.cards[_wrap(_index + _dir)];
    final tc = t.clamp(0.0, 1.08);
    final children = <Widget>[
      // The next card: behind (14 px lower, 94 %, dimmed) rising into place;
      // the shadow moves over to it.
      _placed(
        incoming,
        h,
        dy: 14 * (1 - tc),
        scale: 0.94 + 0.06 * tc,
        opacity: n < 2 ? 0 : 1,
        // Light: a dark edge under the white card looked dirty (clean look,
        // owner 2026-12-24).
        dim: 0.06 * (1 - tc),
        shadow: tc.clamp(0.0, 1.0),
      ),
    ];
    // The old card: a short sideways slide (~35 % of its width), 6 % smaller,
    // fades.
    if (t < 1) {
      final p = t.clamp(0.0, 1.0);
      final fade = ((p - 0.55) / 0.3).clamp(0.0, 1.0);
      final ss = fade * fade * (3 - 2 * fade);
      children.add(
        _placed(
          current,
          h,
          dx: -_dir * 0.35 * _width * t,
          dy: 0,
          scale: 1 - 0.06 * p,
          opacity: 1 - ss,
          dim: 0,
          shadow: (1 - 2 * p).clamp(0.0, 1.0),
          interactive: true,
        ),
      );
    }
    // Clipped at the TOP only: the old card never draws over the content
    // above; the sides and bottom stay open so the shadow stays soft.
    return ClipRect(
      clipper: const _TopClip(),
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }

  /// One card beside the other. Only the one in place is touched and read.
  Widget _row(double h, double t) {
    final step = _travel;
    final many = widget.cards.length > 1;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final at in many ? const [-1, 1, 0] : const [0])
          Positioned(
            key: ValueKey('row-place-$at'),
            top: 0,
            left: 0,
            right: 0,
            child: Transform.translate(
              offset: Offset((at - _dir * t) * step, 0),
              child: IgnorePointer(
                ignoring: at != 0,
                child: ExcludeSemantics(
                  excluding: at != 0,
                  child: _card(widget.cards[_wrap(_index + at)], h, shadow: 1),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _placed(
    SearchingCardSettings card,
    double h, {
    double dx = 0,
    required double dy,
    required double scale,
    required double opacity,
    required double dim,
    required double shadow,
    bool interactive = false,
  }) {
    Widget child = _card(card, h, shadow: shadow);
    if (dim > 0) {
      child = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.black.withValues(alpha: dim.clamp(0, 1)),
          BlendMode.srcATop,
        ),
        child: child,
      );
    }
    child = Transform.translate(
      offset: Offset(dx, dy),
      child: Transform.scale(
        scale: scale,
        child: Opacity(opacity: opacity.clamp(0, 1), child: child),
      ),
    );
    return interactive
        ? child
        : IgnorePointer(child: ExcludeSemantics(child: child));
  }

  Widget _dots() {
    final n = widget.cards.length;
    final t = _t.value;
    final active = t > 0.5 ? _wrap(_index + _dir) : _index;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          AnimatedContainer(
            key: ValueKey('stack-dot-$i'),
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
            width: i == active ? (widget.row ? 18 : 16) : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == active ? RiderLook.ink : const Color(0xFFC9CDD5),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }

  Widget _card(SearchingCardSettings card, double h, {required double shadow}) {
    final imageH = widget.row && _width > 0
        ? _width * 406 / 846
        : h * 178 / 360;
    final corner = BorderRadius.circular(widget.row ? 20 : 26);
    // A fixed-size card (Smart Stack): large text is capped so the band
    // never overflows; the texts are short (title 1 line, text 2 lines).
    // The card body repaints alone (the moving layers only re-composite it).
    final body = RepaintBoundary(child: _body(card, imageH));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Container(
        key: ValueKey('searching-card-${card.id}'),
        height: h,
        decoration: BoxDecoration(
          borderRadius: corner,
          color: Colors.white,
          boxShadow: widget.row
              ? const [
                  BoxShadow(
                    color: Color(0x12263454),
                    blurRadius: 20,
                    offset: Offset(0, 6),
                  ),
                ]
              : shadow > 0
              ? [
                  BoxShadow(
                    color: const Color(
                      0xFF282C38,
                    ).withValues(alpha: .10 * shadow),
                    blurRadius: 36,
                    offset: const Offset(0, 18),
                  ),
                ]
              : null,
        ),
        // Painted over the picture; it takes no room.
        foregroundDecoration: BoxDecoration(
          borderRadius: corner,
          border: Border.all(color: RiderLook.cardFrame),
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      ),
    );
  }

  Widget _body(SearchingCardSettings card, double imageH) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: imageH, child: _image(card)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // L-SEARCH-LARGE-CUTS: the card keeps its size and its one
                // title line; a title too long for it ("Enregistrez vos
                // adresses" on 320) is written just small enough, no "…".
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    card.titleIn(widget.lang),
                    maxLines: 1,
                    style: SearchingCardStack._titleStyle,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  card.textIn(widget.lang),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SearchingCardStack._textStyle,
                ),
                const Spacer(),
                // A 48 px tap area (a11y) around the visual pill.
                InkWell(
                  key: ValueKey('searching-card-button-${card.id}'),
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    stopAuto();
                    widget.onAction(card.id);
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: 1,
                      child: DecoratedBox(
                        decoration: const ShapeDecoration(
                          color: RiderLook.ink,
                          shape: StadiumBorder(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          child: Text(
                            card.buttonIn(widget.lang),
                            style: moveraFont(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -.2,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _image(SearchingCardSettings card) {
    // An app picture (the payment card after a change of method): a car
    // without background, shown whole on the card's colour.
    if (card.image case final own? when own.startsWith('assets/')) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        child: Image.asset(own, fit: BoxFit.contain),
      );
    }
    final builtIn = SvgPicture.asset(
      SearchingCardStack.builtInImages[card.id] ??
          SearchingCardStack.builtInImages['safety']!,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
    return searchingImage(card.image, builtIn);
  }
}

/// Decoded data-URL pictures by source, so a picture is decoded once and
/// the same bytes (the same [MemoryImage]) are reused on every frame.
final _decoded = <String, Uint8List?>{};

Uint8List? _decode(String source) {
  if (_decoded.containsKey(source)) return _decoded[source];
  Uint8List? bytes;
  try {
    bytes = base64Decode(source.substring(source.indexOf(',') + 1));
  } catch (_) {
    bytes = null;
  }
  if (_decoded.length >= 16) _decoded.remove(_decoded.keys.first);
  return _decoded[source] = bytes;
}

/// An admin picture (https link or data URL) over the built-in one: the
/// built-in shows while a link loads or when it fails.
Widget searchingImage(String? source, Widget builtIn) {
  if (source == null) return builtIn;
  if (source.startsWith('data:image/')) {
    final bytes = _decode(source);
    if (bytes == null) return builtIn;
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => builtIn,
    );
  }
  return Image.network(
    source,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) =>
        progress == null ? child : builtIn,
    errorBuilder: (_, _, _) => builtIn,
  );
}

/// A horizontal drag that claims only a mostly-horizontal move
/// (|dx| > |dy| once past the slop); a mostly-vertical move is rejected so
/// the sheet's vertical drag / scroll wins the arena. The direction is read
/// from the FIRST finger of the gesture; every pointer's state is dropped
/// when it lifts, is cancelled or rejected, so a two-finger touch never
/// leaves stale state behind (review round 2, 2026-12-03).
class _HorizontalOnlyDrag extends HorizontalDragGestureRecognizer {
  _HorizontalOnlyDrag() : super(debugOwner: null);

  final _start = <int, Offset>{};
  final _now = <int, Offset>{};
  int? _primary;
  bool _won = false;

  void _forget(int pointer) {
    _start.remove(pointer);
    _now.remove(pointer);
    if (_primary == pointer) {
      _primary = _start.isEmpty ? null : _start.keys.first;
    }
  }

  void _reset() {
    _start.clear();
    _now.clear();
    _primary = null;
    _won = false;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_start.isEmpty) _reset();
    _primary ??= event.pointer;
    _start[event.pointer] = event.position;
    _now[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    final p = event.pointer;
    if (event is PointerMoveEvent && _start.containsKey(p)) {
      _now[p] = event.position;
      if (!_won && p == _primary) {
        final d = event.position - _start[p]!;
        final slop = computeHitSlop(event.kind, gestureSettings);
        if (d.dy.abs() >= d.dx.abs() && d.distance > slop) {
          // Mostly vertical: step aside for the whole gesture.
          final all = _start.keys.toList();
          _reset();
          for (final q in all) {
            resolvePointer(q, GestureDisposition.rejected);
            stopTrackingPointer(q);
          }
          return;
        }
      }
    }
    super.handleEvent(event);
    if (event is PointerUpEvent || event is PointerCancelEvent) _forget(p);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    if (!super.hasSufficientGlobalDistanceToAccept(
      pointerDeviceKind,
      deviceTouchSlop,
    )) {
      return false;
    }
    final p = _primary;
    if (p == null || !_start.containsKey(p)) return false;
    final d = _now[p]! - _start[p]!;
    return d.dx.abs() > d.dy.abs();
  }

  @override
  void acceptGesture(int pointer) {
    _won = true;
    super.acceptGesture(pointer);
  }

  @override
  void rejectGesture(int pointer) {
    _forget(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _reset();
    super.didStopTrackingLastPointer(pointer);
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }
}

class _TopClip extends CustomClipper<Rect> {
  const _TopClip();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-size.width, 0, size.width * 2, size.height + 200);

  @override
  bool shouldReclip(_TopClip oldClipper) => false;
}
