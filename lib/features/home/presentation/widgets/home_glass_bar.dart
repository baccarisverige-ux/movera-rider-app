import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart'
    show LiquidGlassNavEntry;
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart'
    show tabLabelFit;
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';

/// The drawn bottom bar (owner, "New rider design"): a pill of glass with a
/// grey bubble under the chosen tab. A tap slides the bubble, its leading
/// edge first, and the chosen icon shakes a little. A finger can also carry
/// the bubble to another tab. The parent owns the selection.
///
/// Before it was `LensTabBar` (kept).
class HomeGlassBar extends StatefulWidget {
  const HomeGlassBar({
    super.key,
    required this.entries,
    required this.glyphs,
    required this.selectedIndex,
    this.contentBehind,
    this.surfaceKey,
  });

  final List<LiquidGlassNavEntry> entries;
  final List<HomeGlyph> glyphs;
  final int selectedIndex;

  /// Whether a page runs on behind the bar; only then is it blurred there.
  final ValueListenable<bool>? contentBehind;
  final Key? surfaceKey;

  static double get width => HomeDesign.s(296);
  static double get height => HomeDesign.s(62);

  static const Color fill = Color(0x80FAFBFC);
  static const Color bubble = Color(0x1F6E7480);
  static const Color labelGrey = Color(0xFF7C8088);

  /// Blur 7 and a little more colour, as the design's glass.
  static ui.ImageFilter get glass => ui.ImageFilter.compose(
    outer: const ColorFilter.matrix(<double>[
      1.5512, -.5006, -.0506, 0, 0, //
      -.1488, 1.1994, -.0506, 0, 0, //
      -.1488, -.5006, 1.6494, 0, 0, //
      0, 0, 0, 1, 0, //
    ]),
    inner: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
  );

  @override
  State<HomeGlassBar> createState() => HomeGlassBarState();
}

class HomeGlassBarState extends State<HomeGlassBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: 1,
  );

  /// The bubble's place in tabs: its left and right edge.
  late (double, double) _from = _rest(widget.selectedIndex);
  late int _shown = widget.selectedIndex;
  int _before = -1;
  double? _finger;

  static (double, double) _rest(int i) => (i.toDouble(), i + 1.0);

  double get _seconds => _move.isAnimating
      ? _move.value * _move.duration!.inMicroseconds / 1e6
      : 10;

  (double, double) get _now {
    final finger = _finger;
    if (finger != null) return (finger, finger + 1);
    final to = _rest(_shown);
    final t = _seconds;
    final lead = HomeDesign.spring(t, 21);
    final lag = HomeDesign.spring(t - .03, 13);
    final right = to.$1 >= _from.$1;
    return (
      _from.$1 + (to.$1 - _from.$1) * (right ? lag : lead),
      _from.$2 + (to.$2 - _from.$2) * (right ? lead : lag),
    );
  }

  /// The bubble's middle, in tabs (0 = the first tab).
  @visibleForTesting
  double get position => (_now.$1 + _now.$2 - 1) / 2;

  @override
  void didUpdateWidget(HomeGlassBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != _shown) _go(widget.selectedIndex);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  void _go(int index) {
    _from = _now;
    _finger = null;
    if (index != _shown) _before = _shown;
    _shown = index;
    if (MoveraMotion.reduced(context)) {
      _move.value = 1;
      setState(() {});
    } else {
      _move.forward(from: 0);
    }
  }

  void _tap(int index) {
    final entry = widget.entries[index];
    if (entry.canOpen?.call() == false) return;
    HapticFeedback.selectionClick();
    entry.onTap();
  }

  double _tabAt(double x, double pad, double pitch) =>
      ((x - pad) / pitch - .5).clamp(0.0, widget.entries.length - 1.0);

  void _drop() {
    final finger = _finger;
    if (finger == null) return;
    final index = finger.round();
    // A tab that cannot open now: the bubble goes back.
    final opens = widget.entries[index].canOpen?.call() != false;
    _go(opens ? index : widget.selectedIndex);
    if (opens && index != widget.selectedIndex) _tap(index);
  }

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final count = widget.entries.length;
    final pad = s(4);
    final tabW = s(74);
    final pitch = count < 2
        ? tabW
        : (HomeGlassBar.width - 2 * pad - tabW) / (count - 1);
    final radius = HomeGlassBar.height / 2;
    return SizedBox(
      key: widget.surfaceKey,
      width: HomeGlassBar.width,
      height: HomeGlassBar.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (d) =>
            setState(() => _finger = _tabAt(d.localPosition.dx, pad, pitch)),
        onHorizontalDragUpdate: (d) =>
            setState(() => _finger = _tabAt(d.localPosition.dx, pad, pitch)),
        onHorizontalDragEnd: (_) => _drop(),
        onHorizontalDragCancel: _drop,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _BarShadow(radius: radius)),
            ),
            Positioned.fill(
              child: ValueListenableBuilder<bool>(
                valueListenable:
                    widget.contentBehind ?? const AlwaysStoppedAnimation(false),
                builder: (context, behind, child) => behind
                    ? ClipRRect(
                        key: const ValueKey('home-glass-blur'),
                        borderRadius: BorderRadius.circular(radius),
                        child: BackdropFilter(
                          filter: HomeGlassBar.glass,
                          child: const SizedBox.expand(),
                        ),
                      )
                    : const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _BarGlass(radius: radius),
                foregroundPainter: SilverEdge(radius: radius),
              ),
            ),
            AnimatedBuilder(
              animation: _move,
              builder: (context, _) {
                final (left, right) = _now;
                return Positioned(
                  key: const ValueKey('home-bar-bubble'),
                  left: pad + left * pitch,
                  top: pad,
                  width: (right - left - 1) * pitch + tabW,
                  height: HomeGlassBar.height - 2 * pad,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: HomeGlassBar.bubble,
                      borderRadius: BorderRadius.circular(radius - pad),
                    ),
                  ),
                );
              },
            ),
            for (var i = 0; i < count; i++)
              Positioned(
                left: pad + i * pitch,
                width: tabW,
                top: 0,
                bottom: 0,
                child: _item(i),
              ),
          ],
        ),
      ),
    );
  }

  Widget _item(int i) {
    final entry = widget.entries[i];
    final s = HomeDesign.s;
    return MoveraHitArea(
      label: entry.label,
      selected: i == _shown,
      onTap: () => _tap(i),
      minWidth: 0,
      minHeight: 0,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _move,
          builder: (context, _) {
            final t = _seconds;
            final on = i == _shown;
            final k = HomeDesign.clamp01(t / .2);
            final blue = on ? k : (i == _before && t < .2 ? 1 - k : 0.0);
            final shake = on ? HomeDesign.shake(t) : 0.0;
            return SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Column(
                children: [
                  SizedBox(height: s(12.5)),
                  Transform.translate(
                    offset: Offset(s(2.1) * shake, 0),
                    child: Transform.rotate(
                      angle: 5 * math.pi / 180 * shake,
                      child: HomeGlyphIcon(
                        widget.glyphs[i],
                        size: s(22),
                        color: Color.lerp(
                          HomeDesign.icon,
                          HomeDesign.blue,
                          blue,
                        )!,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(s(5), s(4), s(5), 0),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: tabLabelFit(
                          context,
                          entry.label,
                          HomeDesign.text(
                            10.2,
                            weight: FontWeight.w500,
                            color: Color.lerp(
                              HomeGlassBar.labelGrey,
                              HomeDesign.blueWord,
                              blue,
                            )!,
                            height: 1.21,
                          ),
                          (scaler, style) => Text(
                            entry.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            textScaler: scaler,
                            style: style,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The bar's soft shadow, only outside it: the glass shows what is behind.
class _BarShadow extends CustomPainter {
  const _BarShadow({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect((Offset.zero & size).inflate(70))
          ..addRRect(r),
      )
      ..drawRRect(
        r.shift(const Offset(0, 8)),
        Paint()
          ..color = const Color(0x2119202D)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BarShadow old) => old.radius != radius;
}

/// The glass itself: milky white, lit at its upper edge and from below.
class _BarGlass extends CustomPainter {
  const _BarGlass({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(r, Paint()..color = HomeGlassBar.fill);
    canvas
      ..save()
      ..clipRRect(r);
    void inner(Offset shift, double sigma, Color color) => canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(40))
        ..addRRect(r.shift(shift)),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
    inner(const Offset(0, -6), 6, const Color(0x59FFFFFF));
    inner(const Offset(0, 1.5), .5, const Color(0xF2FFFFFF));
    canvas.restore();
    canvas.drawRRect(
      r.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xBFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_BarGlass old) => old.radius != radius;
}
