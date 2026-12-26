import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart'
    show LiquidGlassNavEntry;
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// LENS-BAR (owner approved mockup 2026-12-13, Rules
/// plan/mockups/tab-lens.py and plan/APPLE-TAB-RESEARCH-2026-12-13.md):
/// Home's Flutter tab bar (Android, older iOS, web, and the backup of the
/// iOS 26 system bar).
///
/// At rest: a floating capsule rgb(250,251,251) with a 1 px rgb(254) outline
/// and a soft shadow; the selected tab sits on a flat grey bubble
/// rgb(231,232,233) inside the bar. No lens, no ring.
///
/// A finger on the bar lifts the bubble into a clear white lens within
/// 50 ms (1.28x the bubble's width, a little taller than the bar), the bar
/// grows 5% and turns white. A tap glides the lens to the tapped tab on a
/// spring fitted to the measured travel (fast start, ~1-2% overshoot, no
/// bounce back), stretching with its speed; on arrival it settles back into
/// the grey bubble in 150 ms with a small bob. A horizontal slide carries the
/// lens with the finger and, on release, snaps it to the nearest tab.
///
/// Inside the lens the tabs are drawn magnified (1.28x wide, 1.06x tall) in
/// their selected (blue, filled) look, bent outward near the see-through
/// ends with a slight colour split. An end of the lens past the bar's end
/// shows a solid edge (white line, grey band, faint pastel fringes); an end
/// over the bar is see-through. With reduce motion the selection simply
/// moves, without the lens.
///
/// The parent owns the selection: a tap or slide calls the entry's onTap at
/// once (the page opens), the bar shows the new tab blue when the lens lands.
class LensTabBar extends StatefulWidget {
  const LensTabBar({
    super.key,
    required this.entries,
    required this.selectedIndex,
    this.selectedInk = const Color(0xFF0A84FF),
    this.unselectedInk = const Color(0xFF000000),
    this.barWidth,
    this.surfaceKey,
  });

  final List<LiquidGlassNavEntry> entries;
  final int selectedIndex;
  final Color selectedInk;
  final Color unselectedInk;

  /// The capsule's width (measured 295 of 402 pt); null fills the slot.
  /// It never grows past the slot.
  final double? barWidth;

  /// Put on the box of the resting capsule (tests and layout read its rect).
  final Key? surfaceKey;

  /// Owner 2026-12-26: more see-through, the values his picture was drawn
  /// with: white at 36 %, the bubble at 15 %. No blur (Home bans it over the
  /// map, UI-13; under the bar lies the sheet's plain white).
  static const Color barRest = Color(0x5CFFFFFF);
  static const Color barPressed = Color(0xFFFFFFFF);
  static const Color barOutline = Color(0xFFFEFEFE);
  static const Color bubble = Color(0x263C465A);
  static const Color band = Color(0xFFE1E3E4);
  static const Color fringeWarm = Color(0xFFFAD6D6);
  static const Color fringeYellow = Color(0xFFFFF7CD);
  static const Color fringeCool = Color(0xFFCED6FF);
  static const Color fringeCyan = Color(0xFFD4FAFA);

  /// Lens size against the bubble, and the bar's growth, while lifted.
  static const double lensWiden = 0.28;
  static const double barGrow = 0.05;

  /// TF120 (owner): the lens centre shows what is behind unchanged
  /// (pass-through); the zoom sits in the rim just inside the contour.
  static const double magnifyX = 1.0;
  static const double magnifyY = 1.0;

  /// Rim zoom (and bend) toward the lens ends, fading to none inward.
  static const double rimZoomX = 1.12;
  static const double rimZoomY = 1.04;

  /// Most the lens stretches with its speed.
  static const double maxStretch = 0.40;

  /// Lift (finger down) and landing times.
  static const Duration liftTime = Duration(milliseconds: 50);

  /// TF120 (owner): the landing shape change is 20% faster (was 150 ms).
  static const Duration landTime = Duration(milliseconds: 120);

  /// TF120: the white shrunk bar inside the lens (its half-grey contour,
  /// inset from the lens edge as a share of the lens height) is 12% bigger
  /// than before (inset 0.165 -> 0.125: 0.67 h -> 0.75 h tall).
  static const double shrunkBarInset = 0.125;

  /// The grey band is full out to [bandFullTo] and fades smoothly to
  /// nothing at [bandClearAt] (half grey at [shrunkBarInset]).
  static const double bandFullTo = 0.085;

  /// Rim light strength of the thin outer line (v10: 0.25, was a solid
  /// white rim that read as a second ring).
  static const double rimLight = 0.25;
  static const double bandClearAt = 0.165;

  /// Grey band strength (0..1) at an inset [u] (share of the lens height
  /// from its edge): a smoothstep, continuous, no hard ring.
  static double bandAlpha(double u) {
    if (u <= bandFullTo) return 1;
    if (u >= bandClearAt) return 0;
    final x = (u - bandFullTo) / (bandClearAt - bandFullTo);
    return 1 - x * x * (3 - 2 * x);
  }

  /// How much the bar seen through the lens is shrunk at a radial
  /// (elliptical) distance [r] from the lens centre (0 centre, 1 edge):
  /// strongest in the middle, easing smoothly to none at the edge.
  static double shrinkAt(double r) {
    final x = r.clamp(0.0, 1.0);
    return 1 - x * x * (3 - 2 * x);
  }

  /// Lens stretch along its motion for a speed in tabs per second (jelly).
  static double stretchFor(double velocity) =>
      math.min(velocity.abs() * 0.022, maxStretch);

  /// TF120 rest layout: the Activity clock is drawn 0.95x (65 -> 62 px@3x).
  static double iconScaleFor(String asset) =>
      asset.contains('activity') ? 0.95 : 1.0;

  /// Finger-down swell (soft spring, slight overshoot) and the release
  /// settle wobble of the bubble (one small wobble).
  static double swellAt(double t) {
    if (t <= 0) return 0;
    const w = 38.0, z = 0.55;
    final wd = w * math.sqrt(1 - z * z);
    return 0.06 * math.exp(-z * w * t) * math.sin(wd * t);
  }

  static double settleAt(double t) {
    if (t <= 0 || t > 0.3) return 0;
    return 0.05 * math.exp(-t / 0.06) * math.sin(2 * math.pi * t / 0.16);
  }

  /// The landing starts this long after the glide started (measured 330 ms
  /// from the touch, 50 ms of it the lift).
  static const Duration landAfter = Duration(milliseconds: 280);

  /// Spring fitted to the measured Home->Account travel (0.45 / 1 / 1.5 /
  /// 1.95 / ... / 3.04 / 3 tabs at 25 ms steps): natural frequency 14 rad/s,
  /// damping ratio 0.81, starting speed 6 x the distance per second.
  static const SpringDescription glide = SpringDescription(
    mass: 1,
    stiffness: 196,
    damping: 22.68,
  );
  static const double glideStartSpeed = 6;

  @override
  State<LensTabBar> createState() => LensTabBarState();
}

class LensTabBarState extends State<LensTabBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Duration _now = Duration.zero;

  /// Lens centre in tabs (0 = first tab).
  late double _pos;
  double _vel = 0;
  late int _target;

  /// The tab drawn blue outside the lens (changes when the lens lands).
  late int _shown;

  /// 0 = flat bubble, 1 = lens (a little above 1 during the landing bob).
  double _lift = 0;

  bool _fingerDown = false;
  Duration? _pressAt;
  bool _dragging = false;
  double _finger = 0;

  SpringSimulation? _sim;
  Duration? _simAt;
  double _simFrom = 0;
  double _simDist = 0;

  Duration? _landAt;
  double _landFrom = 0;

  double _slotW = 1;

  /// Smoothed stretch (the jelly lags the speed a little).
  double _stretch = 0;
  Duration? _settleAt;

  @visibleForTesting
  double get position => _pos;
  @visibleForTesting
  double get lift => _lift;
  @visibleForTesting
  int get shownIndex => _shown;
  @visibleForTesting
  bool get moving => _sim != null || _dragging;

  /// The bar's scale now (1 at rest, 1.05 lifted).
  @visibleForTesting
  double get barScale => 1 + LensTabBar.barGrow * _lift.clamp(0.0, 1.0);

  bool get _reduced => MoveraMotion.reduced(context);

  @override
  void initState() {
    super.initState();
    _target = widget.selectedIndex;
    _shown = widget.selectedIndex;
    _pos = widget.selectedIndex.toDouble();
  }

  @override
  void didUpdateWidget(LensTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != _target && !_dragging) {
      _glideTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _now = Duration.zero;
      _ticker.start();
    }
  }

  void _snap(int index) {
    _sim = null;
    _landAt = null;
    _target = index;
    _pos = index.toDouble();
    _vel = 0;
    _lift = 0;
    _shown = index;
    if (_ticker.isActive) _ticker.stop();
    if (mounted) setState(() {});
  }

  void _glideTo(int index, {double velocity = 0}) {
    if (_reduced) return _snap(index);
    _target = index;
    _landAt = null;
    _simFrom = _pos;
    _simDist = index - _pos;
    // Normalised 0 -> 1; a tap starts at the measured speed, a released
    // slide keeps its own.
    final v = _simDist.abs() < 1e-6
        ? 0.0
        : (velocity != 0 ? velocity / _simDist : LensTabBar.glideStartSpeed);
    _sim = SpringSimulation(LensTabBar.glide, 0, 1, v);
    // The glide waits until the lens is up (50 ms after the touch).
    _wake();
    final press = _pressAt;
    final since = press == null || press > _now ? null : _now - press;
    final wait = since == null ? Duration.zero : LensTabBar.liftTime - since;
    _simAt = _now + (wait.isNegative || _lift >= 1 ? Duration.zero : wait);
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _now = elapsed;
    final lifted = _fingerDown || _dragging || _sim != null;
    if (_dragging) {
      // The lens trails the finger (its back edge lags a little).
      final next = _pos + (_finger - _pos) * (1 - math.exp(-dt * 28));
      _vel = dt > 0 ? (next - _pos) / dt : 0;
      _pos = next;
    } else if (_sim != null) {
      final t = math.max(0, (elapsed - _simAt!).inMicroseconds) / 1e6;
      final sim = _sim!;
      _pos = _simFrom + _simDist * sim.x(t);
      _vel = _simDist * sim.dx(t);
      final landTime = LensTabBar.landAfter.inMicroseconds / 1e6;
      final arrived =
          (t >= landTime && (_pos - _target).abs() < 0.06) || sim.isDone(t);
      if (arrived && !_fingerDown && _landAt == null) {
        _startLanding(elapsed);
      }
      if (sim.isDone(t)) {
        _sim = null;
        _pos = _target.toDouble();
        _vel = 0;
      }
    } else {
      _vel = 0;
    }
    final want = LensTabBar.stretchFor(_vel);
    _stretch += (want - _stretch) * (1 - math.exp(-dt * 24));
    if (_stretch < 1e-4) _stretch = 0;
    if (_landAt != null) {
      final p =
          (elapsed - _landAt!).inMicroseconds /
          LensTabBar.landTime.inMicroseconds;
      if (p >= 1) {
        // Landed: the bubble rests exactly on the tab (the spring's last
        // fraction of a percent is not drawn).
        _landAt = null;
        _lift = 0;
        _shown = _target;
        _settleAt = elapsed;
        if (!_dragging) {
          _sim = null;
          _pos = _target.toDouble();
          _vel = 0;
        }
      } else {
        _lift = _landFrom * (1 - p) * (1 + 0.08 * math.sin(p * math.pi));
      }
    } else if (lifted) {
      _lift = math.min(
        1,
        _lift + dt / (LensTabBar.liftTime.inMicroseconds / 1e6),
      );
    } else if (_lift > 0) {
      _startLanding(elapsed);
    }
    if (_settleAt != null && (elapsed - _settleAt!).inMilliseconds > 300) {
      _settleAt = null;
    }
    final idle =
        _settleAt == null &&
        _stretch == 0 &&
        _sim == null &&
        _landAt == null &&
        !_dragging &&
        !_fingerDown &&
        _lift == 0;
    setState(() {});
    if (idle) _ticker.stop();
  }

  void _startLanding(Duration at) {
    _landAt = at;
    _landFrom = _lift.clamp(0.0, 1.0);
  }

  // Touch handling.

  void _down(PointerDownEvent e) {
    if (_reduced) return;
    _fingerDown = true;
    _landAt = null;
    _settleAt = null;
    _wake();
    _pressAt = _now;
  }

  void _up(PointerEvent e) {
    _fingerDown = false;
    // The glide may still wait for this touch's lift (a tap); a later
    // ticker restart must not read it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _pressAt = null);
    if (_ticker.isActive || _lift > 0) _wake();
  }

  void _tap(int index) {
    final entry = widget.entries[index];
    if (entry.canOpen?.call() == false) {
      if (_target != widget.selectedIndex) _glideTo(widget.selectedIndex);
      return;
    }
    if (!entry.selects) {
      entry.onTap();
      return;
    }
    if (_reduced) {
      _snap(index);
    } else {
      _glideTo(index);
    }
    entry.onTap();
  }

  double _tabAt(double localX) =>
      (localX / _slotW - 0.5).clamp(0.0, widget.entries.length - 1.0);

  void _dragStart(DragStartDetails d, double rowLeft) {
    if (_reduced) return;
    _dragging = true;
    _sim = null;
    _landAt = null;
    _finger = _tabAt(d.localPosition.dx - rowLeft);
    _wake();
  }

  void _dragUpdate(DragUpdateDetails d, double rowLeft) {
    if (!_dragging) return;
    _finger = _tabAt(d.localPosition.dx - rowLeft);
  }

  void _dragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final index = _pos.round().clamp(0, widget.entries.length - 1);
    final entry = widget.entries[index];
    if (!entry.selects || entry.canOpen?.call() == false) {
      _glideTo(widget.selectedIndex);
      if (!entry.selects) entry.onTap();
      return;
    }
    final velocity = (d.primaryVelocity ?? 0) / _slotW;
    _glideTo(index, velocity: velocity.clamp(-30.0, 30.0));
    entry.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight.isFinite ? box.maxHeight : 63.0;
        final bw = math.min(w, widget.barWidth ?? w);
        final bh = h;
        final unit = bh / 63;
        final hitSlop = math.max(0.0, (bh - ResSize.h * 52) / 2);
        final pad = 4 * unit;
        final barLeft = (w - bw) / 2;
        final barRect = Rect.fromLTWH(barLeft, 0, bw, bh);
        final rowLeft = barLeft + pad;
        final count = widget.entries.length;
        _slotW = (bw - 2 * pad) / count;
        final bubbleW = _slotW;
        final bubbleH = bh - 2 * pad;
        final l = _lift.clamp(0.0, 1.1);
        final l1 = l.clamp(0.0, 1.0);
        final stretch = _stretch;
        final press = _pressAt;
        final swell = _fingerDown && press != null && _now >= press
            ? LensTabBar.swellAt((_now - press).inMicroseconds / 1e6)
            : 0.0;
        final settle = _settleAt == null
            ? 0.0
            : LensTabBar.settleAt((_now - _settleAt!).inMicroseconds / 1e6);
        final lensW =
            bubbleW *
            (1 + LensTabBar.lensWiden * l + stretch * l1) *
            (1 + swell);
        // Squashed a little vertically while stretched (volume kept).
        final lensH =
            (bubbleH * (1 + 0.08 * l) + (bh - bubbleH + 5.3 * unit) * l) *
            (1 + swell * 0.6) *
            (1 - 0.35 * stretch * l1);
        // The trailing edge lags: the lens body leans back from its motion.
        final cx =
            rowLeft +
            (_pos + 0.5) * _slotW -
            _vel.sign * stretch * l1 * bubbleW * 0.3;
        final cy = bh / 2 - 2 * unit * l1;
        final lens = Rect.fromCenter(
          center: Offset(cx, cy),
          width: lensW,
          height: lensH,
        );
        final scale = barScale;
        final moving = this.moving;
        Widget row({required bool lensCopy}) => Row(
          children: [
            for (var i = 0; i < count; i++)
              SizedBox(
                width: _slotW,
                height: bh,
                child: _LensTabItem(
                  entry: widget.entries[i],
                  active: lensCopy || (i == _shown && !moving),
                  activeInk: widget.selectedInk,
                  inactiveInk: widget.unselectedInk,
                  hitSlop: hitSlop,
                  semantics: !lensCopy,
                  onTap: () => _tap(i),
                ),
              ),
          ],
        );
        final showLens = l > 0.02;
        final insetL = ((lens.left - barRect.left) / (lensH * 0.3)).clamp(
          0.0,
          1.0,
        );
        final insetR = ((barRect.right - lens.right) / (lensH * 0.3)).clamp(
          0.0,
          1.0,
        );
        return Listener(
          onPointerDown: _down,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (d) => _dragStart(d, rowLeft),
            onHorizontalDragUpdate: (d) => _dragUpdate(d, rowLeft),
            onHorizontalDragEnd: _dragEnd,
            onHorizontalDragCancel: () => _dragEnd(DragEndDetails()),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // The capsule, the resting bubble (fading as the lens
                // lifts; always in the tree so the tabs keep their state)
                // and the tabs.
                // The bar grows while lifted; its laid-out rect (the
                // surface key) stays still.
                Positioned.fromRect(
                  rect: barRect,
                  child: SizedBox(
                    key: widget.surfaceKey,
                    child: Transform.scale(
                      key: const ValueKey('lens-tab-bar-scale'),
                      scale: scale,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _BarPainter(
                                fill: Color.lerp(
                                  LensTabBar.barRest,
                                  LensTabBar.barPressed,
                                  l1,
                                )!,
                              ),
                            ),
                          ),
                          Positioned(
                            left:
                                rowLeft +
                                (_pos + 0.5) * _slotW -
                                barLeft -
                                bubbleW * (1 + settle) / 2,
                            top: pad + bubbleH * settle * 0.3,
                            width: bubbleW * (1 + settle),
                            height: bubbleH * (1 - settle * 0.6),
                            child: Opacity(
                              opacity: 1 - l1,
                              child: DecoratedBox(
                                key: const ValueKey('lens-tab-bubble'),
                                decoration: BoxDecoration(
                                  color: LensTabBar.bubble,
                                  borderRadius: BorderRadius.circular(
                                    bubbleH / 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: pad,
                            top: 0,
                            width: _slotW * count,
                            height: bh,
                            child: row(lensCopy: false),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (showLens)
                  Positioned.fill(
                    child: Transform.scale(
                      scale: scale,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: _Lens(
                            key: const ValueKey('lens-tab-lens'),
                            lens: lens,
                            lift: l1,
                            rowRect: Rect.fromLTWH(
                              rowLeft,
                              0,
                              _slotW * count,
                              bh,
                            ),
                            rowCentreY: bh / 2,
                            solidLeft: 1 - insetL,
                            solidRight: 1 - insetR,
                            unit: unit,
                            jelly: stretch,
                            content: row(lensCopy: true),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One tab: today's item (icon over label, the app font, v8 icons), its
/// taps and semantics; the lens copy takes neither.
class _LensTabItem extends StatelessWidget {
  const _LensTabItem({
    required this.entry,
    required this.active,
    required this.activeInk,
    required this.inactiveInk,
    required this.hitSlop,
    required this.semantics,
    required this.onTap,
  });

  final LiquidGlassNavEntry entry;
  final bool active;
  final Color activeInk;
  final Color inactiveInk;
  final double hitSlop;
  final bool semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final item = PremiumBottomNavItem(
      iconAsset: entry.iconAsset,
      selectedIconAsset: entry.selectedIconInColor
          ? entry.selectedIconAsset
          : null,
      activeInk: activeInk,
      inactiveInk: inactiveInk,
      tintIcon: entry.tintIcon,
      label: entry.label,
      active: active,
      floatingFraction: 1,
      hitSlop: hitSlop,
      drawActiveBackground: false,
      compact: true,
      iconScale: LensTabBar.iconScaleFor(entry.iconAsset),
      onTap: onTap,
    );
    if (semantics) {
      // No Material ink under the lens or the bubble.
      return Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
        ),
        child: item,
      );
    }
    // The lens copy: the same layout as [PremiumBottomNavItem] (active),
    // its label a RichText so finders for the tab labels find the real
    // tabs only.
    final iconSize = ResSize.w * 22 * LensTabBar.iconScaleFor(entry.iconAsset);
    final icon = entry.selectedIconInColor && entry.selectedIconAsset != null
        ? AppIconAsset(entry.selectedIconAsset!, size: iconSize)
        : AppIconAsset(
            entry.iconAsset,
            size: iconSize,
            color: entry.tintIcon ? activeInk : null,
          );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: hitSlop),
          child: SizedBox(
            height: ResSize.h * 52,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: ResSize.w * 2.5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: SizedBox(
                      height: ResSize.w * 22,
                      width: ResSize.w * 30,
                      child: Center(child: icon),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: ResSize.w * 2),
                    // Large text (job C7): the same fit as the tab's name.
                    child: tabLabelFit(
                      context,
                      entry.label,
                      DefaultTextStyle.of(context).style.merge(
                        TextStyle(
                          color: activeInk,
                          fontSize: ResSize.setSp(9.5),
                          fontWeight: fwSemiBold,
                          height: 1.0,
                        ),
                      ),
                      (scaler, style) => RichText(
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        textScaler: scaler ?? MediaQuery.textScalerOf(context),
                        text: TextSpan(text: entry.label, style: style),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({required this.fill});

  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    // Soft diffuse shadow (two layers), only outside the see-through bar,
    // then the fill and a 1 px outline.
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(60))
        ..addRRect(r),
    );
    canvas.drawRRect(
      r.shift(const Offset(0, 8)),
      Paint()
        ..color = const Color(0x14000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawRRect(
      r.shift(const Offset(0, 1)),
      Paint()
        ..color = const Color(0x0A000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.restore();
    canvas.drawRRect(r, Paint()..color = fill);
    canvas.drawRRect(
      r.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = LensTabBar.barOutline,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.fill != fill;
}

/// The lifted glass: shadow, white body, the tabs magnified inside, bent
/// and colour-split near its see-through ends, and the solid edge band
/// where an end reaches past the bar.
class _Lens extends StatelessWidget {
  const _Lens({
    super.key,
    required this.lens,
    required this.lift,
    required this.rowRect,
    required this.rowCentreY,
    required this.solidLeft,
    required this.solidRight,
    required this.unit,
    required this.content,
    this.jelly = 0,
  });

  /// Current stretch (0..maxStretch): the watery rim zoom grows with it so
  /// the lens moves like a drop.
  final double jelly;

  final Rect lens;
  final double lift;
  final Rect rowRect;
  final double rowCentreY;
  final double solidLeft;
  final double solidRight;
  final double unit;
  final Widget content;

  Widget _magnified(double sx, double sy, {double dx = 0}) {
    final m = Matrix4.identity()
      // Centred on the lens (it rides 2 pt above the bar's middle).
      ..translateByDouble(lens.center.dx + dx, lens.center.dy, 0, 1)
      ..scaleByDouble(sx, sy, 1, 1)
      ..translateByDouble(-lens.center.dx, -rowCentreY, 0, 1);
    return Transform(
      transform: m,
      child: Stack(
        clipBehavior: Clip.none,
        children: [Positioned.fromRect(rect: rowRect, child: content)],
      ),
    );
  }

  /// A copy of [child] in one pastel colour at half strength (the warm or
  /// cool part of the colour split).
  static Widget _channel(Widget child, {required bool red}) => ColorFiltered(
    colorFilter: ColorFilter.matrix(<double>[
      0, 0, 0, 0, red ? 250 : 120, //
      0, 0, 0, 0, red ? 150 : 170, //
      0, 0, 0, 0, red ? 170 : 255, //
      0, 0, 0, 0.5, 0,
    ]),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final radius = Radius.circular(lens.height / 2);
    final rr = RRect.fromRectAndRadius(lens, radius);
    final mx = 1 + (LensTabBar.magnifyX - 1) * lift;
    final my = 1 + (LensTabBar.magnifyY - 1) * lift;
    // The see-through rim: the outer 16% ring of the lens at each end that
    // lies over the bar; the content there is bent outward (magnified more)
    // with its red and blue parts a little apart.
    final ring = Path.combine(
      PathOperation.difference,
      Path()..addRRect(rr),
      Path()..addRRect(rr.deflate(lens.height * 0.16)),
    );
    final capW = lens.height * 0.55;
    Widget end(bool left, double clear) {
      final cap = Rect.fromLTRB(
        left ? lens.left - 2 : lens.right - capW,
        lens.top - 2,
        left ? lens.left + capW : lens.right + 2,
        lens.bottom + 2,
      );
      // The colour-split copies stay inside the lens, a little in from
      // its outline so no tinted copy shows at or past the rim.
      final clip = Path.combine(
        PathOperation.intersect,
        Path.combine(
          PathOperation.intersect,
          ring,
          Path()..addRRect(rr.deflate(1.5 * unit)),
        ),
        Path()..addRect(cap),
      );
      final split = 1.6 * unit * (left ? -1 : 1);
      final bent = _magnified(
        mx * (LensTabBar.rimZoomX + 0.5 * jelly),
        my * LensTabBar.rimZoomY,
      );
      return Opacity(
        opacity: clear,
        child: ClipPath(
          // Exactly the lens shape (owner TF121: no ghost letters outside).
          clipper: _PathClip(clip),
          child: Stack(
            children: [
              Positioned.fill(
                child: _channel(
                  _magnified(
                    mx * (LensTabBar.rimZoomX + 0.5 * jelly),
                    my * LensTabBar.rimZoomY,
                    dx: split,
                  ),
                  red: true,
                ),
              ),
              Positioned.fill(
                child: _channel(
                  _magnified(
                    mx * (LensTabBar.rimZoomX + 0.5 * jelly),
                    my * LensTabBar.rimZoomY,
                    dx: -split,
                  ),
                  red: false,
                ),
              ),
              Positioned.fill(child: bent),
            ],
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _LensBodyPainter(rr: rr, lift: lift, unit: unit),
          ),
        ),
        Positioned.fill(
          child: ClipRRect(
            clipper: _RRectClip(rr),
            child: Opacity(
              opacity: lift.clamp(0.0, 1.0),
              child: _magnified(mx, my),
            ),
          ),
        ),
        if (1 - solidLeft > 0.02)
          Positioned.fill(child: end(true, (1 - solidLeft) * lift)),
        if (1 - solidRight > 0.02)
          Positioned.fill(child: end(false, (1 - solidRight) * lift)),
        Positioned.fill(
          child: CustomPaint(
            key: const ValueKey('lens-tab-edge'),
            painter: LensEdgePainter(
              rr: rr,
              lift: lift,
              solidLeft: solidLeft,
              solidRight: solidRight,
            ),
          ),
        ),
      ],
    );
  }
}

class _PathClip extends CustomClipper<Path> {
  const _PathClip(this.path);
  final Path path;
  @override
  Path getClip(Size size) => path;
  @override
  bool shouldReclip(_PathClip old) => true;
}

class _RRectClip extends CustomClipper<RRect> {
  const _RRectClip(this.rr);
  final RRect rr;
  @override
  RRect getClip(Size size) => rr;
  @override
  bool shouldReclip(_RRectClip old) => old.rr != rr;
}

class _LensBodyPainter extends CustomPainter {
  const _LensBodyPainter({
    required this.rr,
    required this.lift,
    required this.unit,
  });

  final RRect rr;
  final double lift;
  final double unit;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      rr.shift(Offset(0, 4 * unit)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * unit),
    );
    canvas.drawRRect(
      rr,
      Paint()..color = Color.lerp(LensTabBar.bubble, Colors.white, lift)!,
    );
  }

  @override
  bool shouldRepaint(_LensBodyPainter old) =>
      old.rr != rr || old.lift != lift || old.unit != unit;
}

/// The lens edge (owner rules): a thin white outer line, faint pastel
/// fringes, and a grey band (13% of the lens height) along the contour; the
/// band shows along the top and bottom middle and at an end that reaches
/// past the bar ([solidLeft] / [solidRight] 1), and fades out at an end
/// lying over the bar (0, see-through).
@visibleForTesting
class LensEdgePainter extends CustomPainter {
  const LensEdgePainter({
    required this.rr,
    required this.lift,
    required this.solidLeft,
    required this.solidRight,
  });

  final RRect rr;
  final double lift;
  final double solidLeft;
  final double solidRight;

  /// Band alpha along x: 1 in the middle, [solidLeft] / [solidRight] over
  /// the round ends.
  static List<double> stopsFor(Rect r) {
    final h = r.height;
    final w = r.width;
    double at(double x) => (x / w).clamp(0.0, 1.0);
    return [at(h * 0.30), at(h * 0.62), at(w - h * 0.62), at(w - h * 0.30)];
  }

  Shader _sweep(Rect r, {required bool outer}) {
    // Outer fringe: cool on the sides, warm on top and bottom; inner swapped.
    final side = outer ? LensTabBar.fringeCool : LensTabBar.fringeWarm;
    final cap = outer ? LensTabBar.fringeWarm : LensTabBar.fringeCool;
    return SweepGradient(
      center: Alignment.center,
      colors: [side, cap, side, cap, side],
      stops: const [0, 0.25, 0.5, 0.75, 1],
    ).createShader(r);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (lift <= 0.02) return;
    final r = rr.outerRect;
    final h = r.height;
    canvas.saveLayer(r.inflate(4), Paint());
    // Outer white line.
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: LensTabBar.rimLight),
    );
    void ring(double t, double width, Paint p) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      canvas.drawRRect(rr.deflate(t), p);
    }

    // v10 (owner TF121): ONE grey band only; the outer fringes (the
    // second, outer ring) are gone.
    // The grey band around the shrunk bar: full near the edge, then a
    // smooth (smoothstep) fade into the white shrunk bar, no hard ring.
    const steps = 16;
    const from = 0.035;
    const to = LensTabBar.bandClearAt;
    const step = (to - from) / steps;
    for (var i = 0; i < steps; i++) {
      final u = from + step * (i + 0.5);
      final a = LensTabBar.bandAlpha(u);
      if (a <= 0) continue;
      ring(
        h * u,
        h * step + 0.3,
        Paint()..color = LensTabBar.band.withValues(alpha: a),
      );
    }
    // One faint inner fringe at half strength (v10), no second ring.
    ring(
      h * 0.130,
      h * 0.012,
      Paint()
        ..shader = _sweep(r, outer: false)
        ..colorFilter = const ColorFilter.mode(
          Color(0x80FFFFFF),
          BlendMode.dstIn,
        ),
    );
    // Fade the edge out at see-through ends, and with the lift.
    final s = stopsFor(r);
    final a = lift.clamp(0.0, 1.0);
    canvas.drawRect(
      r.inflate(4),
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(Offset(r.left, 0), Offset(r.right, 0), [
          Colors.white.withValues(alpha: a * solidLeft),
          Colors.white.withValues(alpha: a),
          Colors.white.withValues(alpha: a),
          Colors.white.withValues(alpha: a * solidRight),
        ], s),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(LensEdgePainter old) =>
      old.rr != rr ||
      old.lift != lift ||
      old.solidLeft != solidLeft ||
      old.solidRight != solidRight;
}
