import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Owner 2026-12-11: the promotion row on Home's sheet is replaced by
/// [PromoTab]; true brings the row back (Rule 21; it is removed later).
abstract final class HomePromotionRow {
  static bool enabled = false;
}

/// Owner 2026-12-11 (approved mockup, claude/promo-bubble-mockup dd25ad6):
/// the promotion tab on Home. A rounded pearl slab tucked into the LEFT
/// screen edge in the middle of the screen, 32 pt out and tilted 7 degrees;
/// the part that shows carries a slim glossy teal stripe with an embossed
/// vertical label (hidden when it does not fit, e.g. Swedish), a white gift
/// and a dot.
///
/// - No promotion: a tap slides it out (a spring), the card shows "No
///   promotions right now" with small teal "COMING SOON" caps circling its
///   border, and it tucks back by itself about 3 s later.
/// - A promotion: it opens by itself once (per promotion and app run) and
///   tucks back. Owner 2026-12-21 (replaces "a tap opens the search"): a
///   tap on the tucked tab slides the card out, a tap on the open card
///   opens the "Where to?" search ([onOpenSearch]); with no tap it tucks
///   back about 3 s later.
/// - Reduce motion: no movement; it shows and hides at once.
///
/// It never computes a price: it shows the server's percentage and rides
/// left, or the server's own picture (`card`).
class PromoTab extends StatefulWidget {
  const PromoTab({
    super.key,
    required this.promotion,
    required this.onOpenSearch,
    this.imageOrigin,
    this.topLimit,
    this.startMiddle,
  });

  /// Owner 2026-12-13: the highest the tucked tab may be dragged: its top
  /// edge never goes above this y (Home passes the top of the menu/places
  /// buttons). Null: the safe area top.
  final double? topLimit;

  /// Owner 2026-12-25 (his picture of Home): where the middle of the tucked
  /// tab stands until the rider drags it, never lower than its lowest place.
  /// Null: the lowest place.
  final double? startMiddle;

  /// The middle of the tab in that picture, under the lower edge of the
  /// menu/places buttons.
  static const double underButtons = 89;

  /// Owner 2026-12-23 ("2 millimeters down"): the lowest place of the tab
  /// and its card is this far under the middle of the screen.
  static const double lower = 12;

  /// Where the rider left the tucked tab, in points above its lowest place;
  /// kept for the app run, not across restarts. Null: not dragged yet, it
  /// stands at [startMiddle].
  static double? sessionLift;

  /// The friction of a flick's glide (a short slide that slows to a stop).
  static const double glideDrag = 0.01;

  /// The active promotion, or null (the empty tab).
  final RiderPromotion? promotion;

  /// A tap while a promotion is active.
  final VoidCallback onOpenSearch;

  /// The API origin the promotion picture's path is on.
  final String? imageOrigin;

  /// Whether Home shows the tab.
  static bool enabled = true;

  static const double tabWidth = 72;
  static const double tabHeight = 110;
  static const double peekOut = 32;
  static const double stripeWidth = 23;

  /// How far the tucked tab reaches into the screen at most: 32 out, 6.4 for
  /// its tilt, 14 while it peeks.
  static const double reach = peekOut + 6.4 + 14;

  /// Where the tab or its card stands now on its layer, tilt and all: Home
  /// keeps the map's logo clear of it.
  static final ValueNotifier<Rect> place = ValueNotifier(Rect.zero);
  static const double tiltDegrees = 7;

  /// The tilted tab's round corner ends this far under the top of [place].
  static const double cornerDrop = 3;
  static const double radius = 26;
  static const double cardWidth = 156;
  static const double cardHeight = 100;
  static const double cardLeft = 16;

  /// The opening spring: damping ratio about 0.86, so it overshoots well
  /// under 3 % and settles in about 450 ms.
  static const SpringDescription openSpring = SpringDescription(
    mass: 1,
    stiffness: 118,
    damping: 18.7,
  );
  static const Duration closeTime = Duration(milliseconds: 350);

  /// How long an empty tab stays open (the marquee included).
  static const Duration emptyOpenFor = Duration(milliseconds: 3000);

  /// How long a promotion stays open when it opens by itself.
  static const Duration promotionOpenFor = Duration(milliseconds: 2600);

  /// The wait after Home shows before a promotion opens by itself.
  static const Duration autoOpenDelay = Duration(milliseconds: 600);

  /// Promotions that already opened by themselves in this app run.
  static final Set<String> autoOpened = <String>{};

  @override
  State<PromoTab> createState() => PromoTabState();
}

@visibleForTesting
class PromoTabState extends State<PromoTab> with TickerProviderStateMixin {
  late final AnimationController _morph = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _marquee = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 60),
  );
  late final AnimationController _peek = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  /// The tab's lift above its lowest place, once the rider dragged it.
  late final AnimationController _lift = AnimationController.unbounded(
    vsync: this,
    value: PromoTab.sessionLift ?? 0,
  );
  double _maxLift = 0;

  /// The lift of [PromoTab.startMiddle] on this screen.
  double _startLift = 0;

  /// How far the tab stands above its lowest place now.
  double get lift => PromoTab.sessionLift == null
      ? _startLift
      : _lift.value.clamp(0.0, _maxLift);

  late final AnimationController _marqueeIn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  Timer? _closeTimer;
  Timer? _autoTimer;
  Timer? _marqueeTimer;

  /// How far the card is open (0 tucked, 1 open; the spring may pass 1 by
  /// less than 3 %).
  @visibleForTesting
  double get openness => _morph.value;

  /// The largest [openness] seen (tests check the overshoot).
  @visibleForTesting
  double maxOpenness = 0;

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _morph.addListener(() => maxOpenness = math.max(maxOpenness, _morph.value));
    _lift.addListener(_keepLiftInside);
    _scheduleAutoOpen();
  }

  void _keepLiftInside() {
    final v = _lift.value;
    final c = v.clamp(0.0, _maxLift);
    if (c != v) {
      _lift
        ..stop()
        ..value = c;
    }
    PromoTab.sessionLift = _lift.value;
  }

  bool get _tucked => _morph.value <= 0.05 && !_morph.isAnimating;

  void _dragStart(DragStartDetails _) {
    _lift.stop();
    // From where it stands, the first time too.
    _lift.value = lift;
  }

  void _dragUpdate(DragUpdateDetails d) {
    if (!_tucked) return;
    _lift.value = (_lift.value - d.delta.dy).clamp(0.0, _maxLift);
  }

  void _dragEnd(DragEndDetails d) {
    if (!_tucked || _reduceMotion) return;
    final v = -d.velocity.pixelsPerSecond.dy;
    if (v.abs() < 50) return;
    _lift.animateWith(FrictionSimulation(PromoTab.glideDrag, _lift.value, v));
  }

  @override
  void didUpdateWidget(PromoTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.promotion?.id != widget.promotion?.id) _scheduleAutoOpen();
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _autoTimer?.cancel();
    _marqueeTimer?.cancel();
    _morph.dispose();
    _lift.dispose();
    _marquee.dispose();
    _peek.dispose();
    _marqueeIn.dispose();
    super.dispose();
  }

  void _scheduleAutoOpen() {
    _autoTimer?.cancel();
    final promotion = widget.promotion;
    if (promotion == null || PromoTab.autoOpened.contains(promotion.id)) {
      return;
    }
    _autoTimer = Timer(PromoTab.autoOpenDelay, () {
      if (!mounted || widget.promotion?.id != promotion.id) return;
      PromoTab.autoOpened.add(promotion.id);
      _open(PromoTab.promotionOpenFor);
    });
  }

  void _open(Duration holdFor) {
    _closeTimer?.cancel();
    _marqueeTimer?.cancel();
    if (_reduceMotion) {
      _morph.value = 1;
      _marqueeIn.value = 1;
    } else {
      _marquee.repeat();
      _morph.animateWith(
        SpringSimulation(PromoTab.openSpring, _morph.value, 1, 0),
      );
      if (widget.promotion == null) {
        _marqueeTimer = Timer(const Duration(milliseconds: 700), () {
          if (mounted) _marqueeIn.forward();
        });
      }
    }
    _closeTimer = Timer(holdFor, _close);
  }

  void _close() {
    _closeTimer?.cancel();
    _marqueeTimer?.cancel();
    if (!mounted) return;
    if (_reduceMotion) {
      _morph.value = 0;
      _marqueeIn.value = 0;
      _marquee.stop();
      return;
    }
    unawaited(
      _morph
          .animateTo(
            0,
            duration: PromoTab.closeTime,
            curve: Curves.easeInOutCubic,
          )
          .whenComplete(() {
            if (!mounted) return;
            _marquee.stop();
            _marqueeIn.value = 0;
          }),
    );
  }

  void _tap() {
    final promotion = widget.promotion;
    if (promotion != null) {
      _autoTimer?.cancel();
      // It showed itself now: no opening by itself on top of the tap.
      PromoTab.autoOpened.add(promotion.id);
      if (_morph.value > 0.5) {
        _close();
        widget.onOpenSearch();
        return;
      }
    }
    if (_morph.value > 0.05 || _morph.isAnimating) return;
    if (!_reduceMotion) {
      unawaited(
        _peek
            .animateTo(1, curve: Curves.easeOutCubic)
            .then(
              (_) => _peek.animateTo(
                0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOutCubic,
              ),
            ),
      );
    }
    _open(PromoTab.emptyOpenFor);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_morph, _lift, _peek, _marquee, _marqueeIn]),
      builder: (context, _) => _layout(context),
    );
  }

  Widget _layout(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : size.height;
        final t = _morph.value;
        final c = t.clamp(0.0, 1.0);
        final nudge = 14 * _peek.value;
        final restLeft = PromoTab.peekOut + nudge - PromoTab.tabWidth;
        final left = restLeft + (PromoTab.cardLeft - restLeft) * t;
        final w =
            PromoTab.tabWidth + (PromoTab.cardWidth - PromoTab.tabWidth) * t;
        final h =
            PromoTab.tabHeight + (PromoTab.cardHeight - PromoTab.tabHeight) * t;
        final angle = -(1 - c) * PromoTab.tiltDegrees * math.pi / 180;
        // The tucked tab's top at the lowest place; it rises at most to
        // [PromoTab.topLimit].
        final middle = height / 2 + PromoTab.lower;
        final restTop = middle - PromoTab.tabHeight / 2;
        final limit = widget.topLimit ?? MediaQuery.paddingOf(context).top;
        _maxLift = math.max(0, restTop - limit);
        final start = widget.startMiddle ?? middle;
        _startLift = (middle - start).clamp(0.0, _maxLift);
        final textIn = Curves.easeOut.transform(
          ((c - 0.72) / 0.28).clamp(0.0, 1.0),
        );
        final top = middle - h / 2 - lift;
        final (sin, cos) = (math.sin(angle).abs(), math.cos(angle));
        PromoTab.place.value = Rect.fromCenter(
          center: Offset(left + w / 2, top + h / 2),
          width: w * cos + h * sin,
          height: h * cos + w * sin,
        );
        return Stack(
          children: [
            Positioned(
              key: const ValueKey('promo-tab'),
              left: left,
              top: top,
              width: w,
              height: h,
              child: Transform.rotate(
                angle: angle,
                child: PointerInterceptor(
                  intercepting: kIsWeb,
                  child: Semantics(
                    button: true,
                    label: context.l10n.promoTabName,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _tap,
                      // The tab follows the finger from where it went down.
                      dragStartBehavior: DragStartBehavior.down,
                      // Owner 2026-12-13: only the tucked tab slides up and
                      // down the edge; a drag never opens it.
                      onVerticalDragStart: _tucked ? _dragStart : null,
                      onVerticalDragUpdate: _tucked ? _dragUpdate : null,
                      onVerticalDragEnd: _tucked ? _dragEnd : null,
                      // Its own text style, wherever it is placed.
                      child: Material(
                        type: MaterialType.transparency,
                        child: _slab(context, h, textIn),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _slab(BuildContext context, double h, double textIn) {
    final shape = BorderRadius.circular(PromoTab.radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        // Light from the top left: a wide soft shadow, a closer one and a
        // fine contact line (no dark halo).
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E2A33).withValues(alpha: 0.09),
            blurRadius: 26,
            spreadRadius: -2,
            offset: const Offset(3, 12),
          ),
          BoxShadow(
            color: const Color(0xFF0E2A33).withValues(alpha: 0.10),
            blurRadius: 6,
            offset: const Offset(1, 3),
          ),
          BoxShadow(
            color: const Color(0xFF0E2A33).withValues(alpha: 0.08),
            blurRadius: 1.2,
            offset: const Offset(0, 0.6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Stack(
          children: [
            // Pearl-white glass. No backdrop blur over the platform map
            // (audit UI-13: costly on the web and low-end Android; the body
            // is nearly opaque anyway).
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFCFFFFFF),
                      Color(0xF7F6F7F9),
                      Color(0xF2EAEDF0),
                    ],
                    stops: [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            // A faint pearl sheen.
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: const Alignment(-1, -1),
                      end: const Alignment(1, 1),
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        Colors.white.withValues(alpha: 0.45),
                        Colors.white.withValues(alpha: 0),
                      ],
                      stops: const [0.25, 0.42, 0.6],
                    ),
                  ),
                ),
              ),
            ),
            // The card's content keeps its open width (it slides under the
            // stripe while the card narrows; it never re-wraps).
            if (textIn > 0)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: PromoTab.cardWidth - PromoTab.stripeWidth,
                child: Opacity(opacity: textIn, child: _content(context)),
              ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: PromoTab.stripeWidth,
              child: _stripe(context, h),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _Bevel(PromoTab.radius)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const List<Shadow> _emboss = [
    Shadow(color: Color(0x40003D38), offset: Offset(0, 0.8), blurRadius: 1),
    Shadow(color: Color(0x33FFFFFF), offset: Offset(0, -0.4)),
  ];

  static TextStyle _font(
    double size,
    FontWeight weight,
    Color color, {
    double? letterSpacing,
    double height = 1.1,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
  );

  Widget _stripe(BuildContext context, double h) {
    final labelStyle = _font(
      7.5,
      FontWeight.w600,
      Colors.white,
      letterSpacing: 1.6,
      height: 1,
    ).copyWith(shadows: _emboss);
    final label = context.l10n.promoTabLabel;
    // The label runs up the stripe above the gift and the dot; a label
    // too long for that (Swedish) is left out: the gift and dot remain.
    final painter = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final room = PromoTab.cardHeight - 2 * 12 - 7 - 11.5 - 6 - 3;
    final showLabel = label.isNotEmpty && painter.width <= room;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF35C7BA), Color(0xFF1DA298), Color(0xFF178B81)],
          stops: [0, 0.48, 1],
        ),
      ),
      child: Stack(
        children: [
          // Gloss on the upper part.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: h * 0.46,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.30),
                    Colors.white.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          // The seam with the glass.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 0.8,
            child: ColoredBox(
              color: const Color(0xFF0F6B63).withValues(alpha: 0.35),
            ),
          ),
          Positioned(
            left: 0.8,
            top: 0,
            bottom: 0,
            width: 0.8,
            child: ColoredBox(color: Colors.white.withValues(alpha: 0.28)),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showLabel) ...[
                  RotatedBox(
                    quarterTurns: 3,
                    child: Text(
                      label,
                      key: const ValueKey('promo-tab-label'),
                      textScaler: TextScaler.noScaling,
                      style: labelStyle,
                    ),
                  ),
                  const SizedBox(height: 7),
                ],
                const Icon(
                  Icons.card_giftcard_rounded,
                  size: 11.5,
                  color: Colors.white,
                  shadows: _emboss,
                ),
                const SizedBox(height: 6),
                Container(
                  width: 3,
                  height: 3,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x40003D38),
                        offset: Offset(0, 0.6),
                        blurRadius: 1,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final promotion = widget.promotion;
    const ink = Color(0xFF12201C);
    if (promotion != null) {
      final card = promotion.card;
      final origin = widget.imageOrigin;
      final fallback = _promotionText(context, promotion, ink);
      if (card == null || origin == null) return fallback;
      return Semantics(
        label: card.alt,
        image: true,
        child: Image.network(
          card.resolve(origin).toString(),
          key: const ValueKey('promo-tab-card-image'),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          errorBuilder: (context, _, _) => fallback,
        ),
      );
    }
    final reduce = _reduceMotion;
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _BorderMarquee(
              text:
                  '${context.l10n.promoTabComingSoon}  ·  '
                  '${context.l10n.promoTabComingSoon}',
              style: _font(
                7,
                FontWeight.w600,
                const Color(0xFF1DA298),
                letterSpacing: 1.5,
              ),
              // A constant 22 pt a second along the border (still when
              // the rider asked for less motion).
              travel: reduce ? 0 : _marquee.value * 60 * 22,
              opacity: Curves.easeOut.transform(_marqueeIn.value),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.l10n.promoTabNone,
              key: const ValueKey('promo-tab-none'),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: _font(
                12.5,
                FontWeight.w600,
                ink,
                letterSpacing: -0.1,
                height: 1.25,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _promotionText(
    BuildContext context,
    RiderPromotion promotion,
    Color ink,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '−${promotion.percentOff}%',
          key: const ValueKey('promo-tab-percent'),
          textScaler: TextScaler.noScaling,
          style: _font(26, FontWeight.w700, ink, letterSpacing: -0.8),
        ),
        const SizedBox(height: 2),
        Text(
          context.l10n.promoTabRidesLeft(promotion.ridesLeft),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textScaler: TextScaler.noScaling,
          style: _font(10.5, FontWeight.w500, const Color(0xFF5E6A70)),
        ),
      ],
    ),
  );
}

/// Small caps travelling along the card's rounded border at a constant
/// speed (like circling text), soft at the head and the tail.
class _BorderMarquee extends CustomPainter {
  _BorderMarquee({
    required this.text,
    required this.style,
    required this.travel,
    required this.opacity,
  });

  final String text;
  final TextStyle style;
  final double travel;
  final double opacity;

  static const double inset = 7;
  static const double fadeLength = 16;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final rect = (Offset.zero & size).deflate(inset);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(19)));
    final metric = path.computeMetrics().first;
    final loop = metric.length;
    final glyphs = <(String, double, double)>[];
    var total = 0.0;
    for (final ch in text.characters) {
      final tp = TextPainter(
        text: TextSpan(text: ch, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      glyphs.add((ch, total, tp.width));
      total += tp.width;
    }
    final head = travel % loop;
    for (final (ch, at, width) in glyphs) {
      final mid = at + width / 2;
      final edge = math.min(mid, total - mid);
      final alpha = (edge / fadeLength).clamp(0.0, 1.0) * opacity;
      if (alpha <= 0.01) continue;
      final tangent = metric.getTangentForOffset((head + mid) % loop);
      if (tangent == null) continue;
      final glyph = TextPainter(
        text: TextSpan(
          text: ch,
          style: style.copyWith(color: style.color!.withValues(alpha: alpha)),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      canvas
        ..save()
        ..translate(tangent.position.dx, tangent.position.dy)
        ..rotate(math.atan2(tangent.vector.dy, tangent.vector.dx));
      glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_BorderMarquee old) =>
      old.travel != travel || old.opacity != opacity || old.text != text;
}

/// The slab's bevel: a crisp light line inside the top edge fading down the
/// sides, a rim that is light at the top left and faintly dark at the
/// bottom right, and a soft inner shade along the bottom.
class _Bevel extends CustomPainter {
  _Bevel(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.6), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [
            Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.15),
            const Color(0xFF0E2A33).withValues(alpha: 0.10),
          ],
          [0, 0.5, 1],
        ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.6), Radius.circular(radius - 1.6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height * 0.5),
          [
            Colors.white.withValues(alpha: 0.8),
            Colors.white.withValues(alpha: 0),
          ],
        ),
    );
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(2),
        Radius.circular(radius - 2),
      ).shift(const Offset(0, -2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
        ..color = const Color(0xFF0E2A33).withValues(alpha: 0.06),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Bevel old) => old.radius != radius;
}
