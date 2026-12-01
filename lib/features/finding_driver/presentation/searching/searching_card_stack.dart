import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';

/// Owner 2026-11-30 (approved searching-sheet-stack-3d.mp4, contract v0.18.192
/// `contract.json#searchingSheet.stack`): the searching cards as an iPhone
/// Smart Stack. ONE card in place, the next one slightly behind; a vertical
/// swipe changes the card with a 3D tilt (the outgoing card tilts back ~40°,
/// flies up, blurs and fades; the next rises from behind); side dots on the
/// right. Auto-advance every [autoAdvanceSeconds] for ONE round, then it stops
/// on the first card; any touch stops it.
class SearchingCardStack extends StatefulWidget {
  const SearchingCardStack({
    super.key,
    required this.cards,
    required this.lang,
    required this.onAction,
    this.autoAdvanceSeconds = 10,
    this.cardHeight = 360,
  });

  final List<SearchingCardSettings> cards;
  final String lang;
  final ValueChanged<String> onAction;

  /// 0 = no auto-advance.
  final int autoAdvanceSeconds;
  final double cardHeight;

  /// The band colour of each card (the approved mockup).
  static const bandColors = <String, Color>{
    'safety': Color(0xFF10264F),
    'payment': Color(0xFF3A2406),
    'places': Color(0xFF2A1758),
    'game': Color(0xFF0F2A22),
  };

  static const builtInImages = <String, String>{
    'safety': 'assets/images/searching/card_safety.jpg',
    'payment': 'assets/images/searching/card_payment.jpg',
    'places': 'assets/images/searching/card_places.jpg',
    'game': 'assets/images/searching/card_game.jpg',
  };

  @override
  State<SearchingCardStack> createState() => SearchingCardStackState();
}

class SearchingCardStackState extends State<SearchingCardStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );
  int _index = 0;
  int _dir = 1;
  Timer? _auto;
  int _autoSteps = 0;
  double _drag = 0;

  /// The card in place (tests and screenshots).
  int get index => _index;
  bool get autoRunning => _auto != null;

  @override
  void initState() {
    super.initState();
    _t.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() {
          _index = _wrap(_index + _dir);
          _t.value = 0;
        });
      }
    });
    _startAuto();
  }

  void _startAuto() {
    final n = widget.cards.length;
    if (widget.autoAdvanceSeconds <= 0 || n < 2) return;
    _auto = Timer.periodic(Duration(seconds: widget.autoAdvanceSeconds), (_) {
      if (!mounted) return;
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

  /// Changes the card: +1 next (up), -1 previous.
  void go(int dir) {
    if (widget.cards.length < 2 || _t.isAnimating) return;
    _dir = dir;
    _t.forward(from: 0);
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
    if (_index >= widget.cards.length) _index = 0;
  }

  @override
  void dispose() {
    _auto?.cancel();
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
      child: GestureDetector(
        key: const ValueKey('searching-card-stack'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => _drag = 0,
        onVerticalDragUpdate: (d) => _drag += d.delta.dy,
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (_drag < -40 || v < -300) {
            go(1);
          } else if (_drag > 40 || v > 300) {
            go(-1);
          }
        },
        child: SizedBox(
          height: h + 16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedBuilder(
                  animation: _t,
                  builder: (context, _) => _layers(h),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: h,
                child: Center(child: _dots()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _layers(double h) {
    final n = widget.cards.length;
    final t = Curves.easeOutCubic.transform(_t.value);
    final current = widget.cards[_index];
    final incoming = widget.cards[_wrap(_index + _dir)];
    final behind = widget.cards[_wrap(_index + _dir * 2)];
    final children = <Widget>[];
    // The card waiting behind the incoming one (only once the change runs).
    if (n > 2 && t > 0) {
      children.add(
        _placed(
          behind,
          h,
          dy: 14 * t,
          scale: 0.94,
          opacity: 0.55 * t,
          dim: 0.2,
        ),
      );
    }
    // The next card: behind (14 px lower, 94 %, dimmed) rising into place.
    children.add(
      _placed(
        incoming,
        h,
        dy: 14 * (1 - t),
        scale: 0.94 + 0.06 * t,
        opacity: n < 2 ? 0 : 1,
        dim: 0.2 * (1 - t),
      ),
    );
    // The outgoing card: tilts back, flies up, blurs and fades.
    final tilt = (_dir > 0 ? 1 : -1) * 0.73 * t; // ~42°
    final out = Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0011)
        ..translateByDouble(0, -_dir * 0.6 * h * t, 160 * t, 1)
        ..rotateX(tilt)
        ..scaleByDouble(1 - 0.1 * t, 1 - 0.1 * t, 1, 1),
      child: Opacity(
        opacity: (1 - t).clamp(0, 1),
        child: t == 0
            ? _card(current, h, shadow: true)
            : ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 3 * t, sigmaY: 3 * t),
                child: _card(current, h, shadow: true),
              ),
      ),
    );
    children.add(out);
    return Stack(clipBehavior: Clip.none, children: children);
  }

  Widget _placed(
    SearchingCardSettings card,
    double h, {
    required double dy,
    required double scale,
    required double opacity,
    required double dim,
  }) => IgnorePointer(
    child: ExcludeSemantics(
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity.clamp(0, 1),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withValues(alpha: dim.clamp(0, 1)),
                BlendMode.srcATop,
              ),
              child: _card(card, h, shadow: false),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _dots() {
    final n = widget.cards.length;
    final t = _t.value;
    final active = t > 0.5 ? _wrap(_index + _dir) : _index;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          AnimatedContainer(
            key: ValueKey('stack-dot-$i'),
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(vertical: 3),
            width: 6,
            height: i == active ? 16 : 6,
            decoration: BoxDecoration(
              color: i == active
                  ? const Color(0xFF111111)
                  : const Color(0xFFCFD5DB),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }

  Widget _card(SearchingCardSettings card, double h, {required bool shadow}) {
    final band =
        SearchingCardStack.bandColors[card.id] ?? const Color(0xFF10264F);
    final imageH = h * 178 / 360;
    // A fixed-size card (Smart Stack): large text is capped so the band
    // never overflows; the texts are short (title 1 line, text 2 lines).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Container(
        key: ValueKey('searching-card-${card.id}'),
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          color: band,
          boxShadow: shadow
              ? const [
                  BoxShadow(
                    color: Color(0x38000000),
                    blurRadius: 36,
                    offset: Offset(0, 18),
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: imageH, child: _image(card)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.titleIn(widget.lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.textIn(widget.lang),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        height: 1.4,
                        color: Colors.white.withValues(alpha: 0.88),
                      ),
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
                              color: Colors.white,
                              shape: StadiumBorder(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 8,
                              ),
                              child: Text(
                                card.buttonIn(widget.lang),
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: band,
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
        ),
      ),
    );
  }

  Widget _image(SearchingCardSettings card) {
    final builtIn = Image.asset(
      SearchingCardStack.builtInImages[card.id] ??
          SearchingCardStack.builtInImages['safety']!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
    );
    return searchingImage(card.image, builtIn);
  }
}

/// An admin picture (https link or data URL) over the built-in one: the
/// built-in shows while a link loads or when it fails.
Widget searchingImage(String? source, Widget builtIn) {
  if (source == null) return builtIn;
  if (source.startsWith('data:image/')) {
    try {
      final bytes = base64Decode(source.substring(source.indexOf(',') + 1));
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => builtIn,
      );
    } catch (_) {
      return builtIn;
    }
  }
  return Image.network(
    source,
    fit: BoxFit.cover,
    loadingBuilder: (context, child, progress) =>
        progress == null ? child : builtIn,
    errorBuilder: (_, _, _) => builtIn,
  );
}

/// Unused helper kept for the angle in degrees (docs).
double degrees(double rad) => rad * 180 / math.pi;
