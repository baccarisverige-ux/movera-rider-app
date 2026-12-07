import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_bottom_nav_item.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// One entry of [LiquidGlassNavRow].
class LiquidGlassNavEntry {
  const LiquidGlassNavEntry({
    required this.iconAsset,
    required this.label,
    required this.onTap,
    this.selects = true,
    this.canOpen,
    this.tintIcon = true,
  });

  final String iconAsset;

  /// False for an icon drawn in its own colours (the blue Account icon,
  /// owner 2026-12-06).
  final bool tintIcon;
  final String label;
  final VoidCallback onTap;

  /// False for an action entry (Schedule): it opens its own flow and never
  /// becomes the selected tab, so it waits for the lens to arrive (at most
  /// [LiquidGlassNavRow.actionDelayMax]) instead of opening at touch-up.
  final bool selects;

  /// When it returns false the entry opens nothing and the lens stays where
  /// it is (the entry shows its own notice, if any).
  final bool Function()? canOpen;
}

/// Home's bottom tabs with a "liquid glass" selection.
///
/// At rest a soft capsule sits under the selected tab. A finger on the bar
/// lifts a clear glass lens there (97x74 pt, the bar 3% larger while
/// pressed); a tap
/// glides it to the tapped tab and opens that tab; a slide carries it along
/// the bar (stretching with its speed, magnifying the icons it passes, with a
/// light tick per icon) and, on release, snaps it to the nearest tab and
/// opens that tab, like a tap (owner 2026-12-04).
///
/// The lens is about 1.4 tabs wide and a little taller than the bar; while
/// sliding it trails the finger through a stiff spring and stretches with its
/// speed. It plays at every sheet position, from the
/// floating bar ([floatingFraction] 1, sheet down) to the docked bar (0, sheet
/// up), where the capsule is smaller and lighter and the glass a little
/// stronger so it reads on white. With reduce motion on, the selection simply
/// moves and the tab opens at once.
///
/// The parent owns the selection: a selecting entry's tap or slide calls its
/// onTap, the parent changes [selectedIndex] and the lens moves there once.
/// An action entry (Schedule) is lit only while its flow opens.
class LiquidGlassNavRow extends StatefulWidget {
  const LiquidGlassNavRow({
    super.key,
    required this.entries,
    this.selectedIndex = 0,
    this.floatingFraction = 0,
    this.hitSlop = 0,
    this.itemHeight = 52,
    this.waterGlass = false,
  });

  final List<LiquidGlassNavEntry> entries;

  /// Owner 2026-12-07 (Android glass bar, prototype): the lens bends what
  /// is behind it like water (a magnifying backdrop with a stronger bend at
  /// its rim) and carries a light 3D look inside. Off = today's bar (iOS
  /// before 26, web). iOS 26+ uses the system bar ([NativeGlassTabBar]).
  final bool waterGlass;
  final int selectedIndex;

  /// 1 = sheet down (floating pill bar), 0 = sheet up (docked bar).
  final double floatingFraction;
  final double hitSlop;
  final double itemHeight;

  /// The longest an action entry ([LiquidGlassNavEntry.selects] false)
  /// waits for the lens before it runs; a tab opens at touch-up.
  static const Duration actionDelayMax = Duration(milliseconds: 160);

  /// How long after an action entry runs the lens waits for its page to
  /// cover the bar before it glides back to [selectedIndex].
  static const Duration actionFallback = Duration(milliseconds: 700);

  /// How much the whole bar grows while a finger is down on it (owner
  /// 2026-12-03, measured from the iOS tab bar: about 3%).
  static const double pressScale = 1.03;

  /// How much the icon and label under the lens are magnified, drawn bold
  /// and dark inside the water lens (owner 2026-12-06 mockup v6: about
  /// 1.2x); the small icon underneath is hidden so nothing shows twice.
  static const double magnifyRest = 1.2;
  static const double magnify = 1.22;

  /// Ink of the magnified icon and label inside the lens.
  static const Color lensInk = Color(0xFF12201C);

  /// Lens sizes in pt (owner 2026-12-03 mockup). Floating bar (sheet down):
  /// 84x56 at rest, 97x74 while touched or moving (about 1.4 tabs wide, a
  /// few pt taller than the bar, fully round). Docked bar (sheet up): it
  /// keeps to the bar, 82 x item height at rest, at most 88 x item+2 touched.
  static const Size lensFloatingRest = Size(84, 56);
  static const Size lensFloating = Size(97, 74);
  static const double lensDockedRestWidth = 82;
  static const double lensDockedWidth = 88;

  /// How long the lens takes to grow when touched (and shrink back).
  static const Duration growDuration = Duration(milliseconds: 100);

  /// Widest stretch along the motion while the lens moves fast.
  static const double maxStretch = 0.15;

  /// A slide whose finger is more than this above the row's top or below its
  /// bottom is cancelled: the lens heads back to [selectedIndex] and lifting
  /// there opens nothing (like iOS).
  static const double cancelSlop = 40;

  @override
  State<LiquidGlassNavRow> createState() => LiquidGlassNavRowState();
}

@visibleForTesting
class LiquidGlassNavRowState extends State<LiquidGlassNavRow>
    with TickerProviderStateMixin {
  /// Release / tap spring: stiffness 450, damping ratio 0.97 (owner
  /// 2026-12-06 "no shake": a smooth glide with a soft stop and no visible
  /// overshoot or wobble; every release still settles within 300 ms; longer
  /// trips scale the stiffness). Was 400 / 0.85.
  @visibleForTesting
  static const double snapRatio = 0.97;
  @visibleForTesting
  static final SpringDescription snapSpring =
      SpringDescription.withDampingRatio(
        mass: 1,
        stiffness: 450,
        ratio: snapRatio,
      );

  /// Finger-follow spring: stiff (stiffness 1400, damping ratio 0.9), so the
  /// lens trails the finger by 1-2 frames and has a real speed to stretch by.
  @visibleForTesting
  static final SpringDescription followSpring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 1400, ratio: 0.9);

  // In tab slots: under a point from the tab centre and nearly still, the
  // spring snaps exactly onto the centre (the lens is perfectly centred).
  static const Tolerance _tolerance = Tolerance(distance: 0.01, velocity: 0.6);

  /// The most speed (tab slots per second) carried into the release snap.
  @visibleForTesting
  static const double maxReleaseVelocity = 4;

  /// Where the finger is during a slide, in tab slots.
  double _finger = 0;

  /// Position of the selection, in tab slots (0 = first tab).
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  )..addListener(_tick);

  /// 0 = lens at rest size, 1 = touched / moving size (smoothstep, 100 ms).
  late final AnimationController _touch = AnimationController(
    vsync: this,
    duration: LiquidGlassNavRow.growDuration,
  )..addListener(_tickTouch);

  void _tickTouch() {
    if (mounted) setState(() {});
  }

  /// 0 = rest, 1 = touched or moving.
  @visibleForTesting
  double get touch => Curves.easeInOut.transform(_touch.value);

  void _updateTouch() {
    if (_reduced) {
      _touch.value = 0;
      return;
    }
    final moving =
        _position.isAnimating && (_position.value - _target).abs() > 0.02;
    final want = _pressed || _dragging || moving;
    if (want && _touch.status != AnimationStatus.forward && _touch.value < 1) {
      _touch.forward();
    } else if (!want &&
        _touch.status != AnimationStatus.reverse &&
        _touch.value > 0) {
      _touch.reverse();
    }
  }

  /// The action entry (Schedule) whose flow is opening; a selecting tab
  /// never sets it: the parent changes [LiquidGlassNavRow.selectedIndex]
  /// and the lens springs there once ([didUpdateWidget]).
  int? _action;

  /// The release speed of the tap or slide that selected a tab, carried into
  /// the one spring [didUpdateWidget] starts.
  double _releaseVelocity = 0;

  Timer? _openTimer;
  Timer? _fallbackTimer;
  bool _dragging = false;
  bool _pressed = false;
  int _lastTickSlot = -1;
  bool _wasActive = true;
  double _slotWidth = 1;

  @visibleForTesting
  double get position => _position.value;

  /// The action entry whose flow is opening, for tests.
  @visibleForTesting
  int? get pending => _action;

  /// Whether a finger is down on the bar (the lens is 12% larger).
  @visibleForTesting
  bool get pressed => _pressed;

  /// 0 = resting capsule, 1 = glass lens fully lifted. The lens is up while
  /// pressed or dragging, and while the spring travels it fades with the
  /// distance left and the speed, so it melts back into the capsule as the
  /// spring settles.
  @visibleForTesting
  double get lift {
    // Owner 2026-11-02: the selected tab always looks touched (glass up).
    if (kGlassAlways && !_reduced) return 1;
    if (_dragging || _pressed) return 1;
    if (!_position.isAnimating) return 0;
    final distance = (_position.value - _target).abs();
    return (distance * 3 + _position.velocity.abs() / 4).clamp(0.0, 1.0);
  }

  bool get _reduced => MoveraMotion.reduced(context);

  void _tick() {
    if (!mounted) return;
    final waiting = _actionWaiting;
    if (waiting != null && (_position.value - waiting).abs() < 0.15) {
      _runAction(waiting);
    }
    if (_dragging) {
      // A light tick each time the glass crosses onto another icon.
      final slot = _position.value.round();
      if (slot != _lastTickSlot) {
        _lastTickSlot = slot;
        HapticFeedback.selectionClick();
      }
    }
    _updateTouch();
    setState(() {});
  }

  double get _target => (_action ?? widget.selectedIndex).toDouble();

  void _springTo(int index, {double velocity = 0}) {
    if (_reduced) {
      _position.value = index.toDouble();
      return;
    }
    // A longer trip gets a proportionally stiffer spring (same damping
    // ratio, same feel), so every release settles within 300 ms, even a
    // flick across the whole bar.
    final distance = (index - _position.value).abs();
    final spring = distance <= 1
        ? snapSpring
        : SpringDescription.withDampingRatio(
            mass: 1,
            stiffness: snapSpring.stiffness * distance,
            ratio: snapRatio,
          );
    _position.animateWith(
      SpringSimulation(
        spring,
        _position.value,
        index.toDouble(),
        velocity,
        // A stiffer spring moves faster near the end too: scale the "still"
        // speed with it so the same position tolerance ends the snap.
        tolerance: Tolerance(
          distance: _tolerance.distance,
          velocity:
              _tolerance.velocity *
              math.sqrt(spring.stiffness / snapSpring.stiffness),
        ),
        snapToEnd: true,
      ),
    );
  }

  /// During a slide the lens chases the finger through [followSpring],
  /// stepped once per frame by the frame's real time (pointer events never
  /// restart it, so it moves smoothly however often the finger reports).
  late final Ticker _follower = createTicker(_followFrame);
  Duration _followLast = Duration.zero;
  double _followVelocity = 0;

  void _follow(double slot) {
    _finger = slot;
    if (_reduced) {
      _position.value = slot;
      return;
    }
    if (!_follower.isActive) {
      _followLast = Duration.zero;
      _followVelocity = 0;
      _follower.start();
    }
  }

  void _followFrame(Duration elapsed) {
    final dt = ((elapsed - _followLast).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _followLast = elapsed;
    if (dt == 0) return;
    final sim = SpringSimulation(
      followSpring,
      _position.value,
      _finger,
      _followVelocity,
    );
    final x = sim.x(dt);
    final v = sim.dx(dt);
    if ((x - _finger).abs() < 0.001 && v.abs() < 0.05) {
      // Caught up with a resting finger: settle exactly and idle the ticker
      // (no frames while the finger stays still).
      _followVelocity = 0;
      _position.value = _finger;
      _follower.stop();
      return;
    }
    _followVelocity = v;
    _position.value = x;
  }

  void _stopFollow() {
    if (_follower.isActive) _follower.stop();
  }

  /// Stretch along the motion (0 = round, [LiquidGlassNavRow.maxStretch] at
  /// full speed); none with reduce motion.
  @visibleForTesting
  double get stretch {
    if (_reduced) return 0;
    final velocity = _dragging
        ? _followVelocity
        : (_position.isAnimating ? _position.velocity : 0.0);
    return (velocity.abs() / 14).clamp(0.0, LiquidGlassNavRow.maxStretch);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An action entry's flow covered the bar (tickers off): it is open, so
    // the lens goes back to the selection silently, out of sight.
    final active = TickerMode.valuesOf(context).enabled;
    if (!active && _wasActive && _action != null) {
      _action = null;
      _fallbackTimer?.cancel();
      _openTimer?.cancel();
      _actionWaiting = null;
      _position.value = widget.selectedIndex.toDouble();
    }
    _wasActive = active;
  }

  @override
  void didUpdateWidget(LiquidGlassNavRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && _action == null) {
      final velocity = _releaseVelocity;
      _releaseVelocity = 0;
      if (!TickerMode.valuesOf(context).enabled) {
        _position.value = widget.selectedIndex.toDouble();
      } else {
        // The one move to the new tab, with the release speed.
        _springTo(widget.selectedIndex, velocity: velocity);
      }
    }
  }

  @override
  void dispose() {
    _openTimer?.cancel();
    _fallbackTimer?.cancel();
    _follower.dispose();
    _position.dispose();
    _touch.dispose();
    super.dispose();
  }

  /// A tap: the glass glides to [index] and its page opens. A tap on the tab
  /// the glass already rests on opens it at once.
  void _select(int index) {
    final entry = widget.entries[index];
    final restingHere =
        _position.value.round() == index && !_position.isAnimating;
    if (index == widget.selectedIndex) {
      _action = null;
      _springTo(index);
      HapticFeedback.mediumImpact();
      entry.onTap();
      return;
    }
    _commit(index, restingHere: restingHere);
  }

  /// The action entry waiting for the lens to arrive, or null.
  int? _actionWaiting;

  /// Opens [index] (a tap, or a released slide). A tab is selected now, on
  /// the touch-up frame: the parent changes [LiquidGlassNavRow.selectedIndex]
  /// and the lens moves once. An action entry waits for the lens, at most
  /// [LiquidGlassNavRow.actionDelayMax].
  void _commit(int index, {double velocity = 0, required bool restingHere}) {
    final entry = widget.entries[index];
    if (entry.canOpen?.call() == false) {
      HapticFeedback.selectionClick();
      if ((_position.value - _target).abs() > 0.01) {
        _springTo(_target.round());
      }
      return;
    }
    _openTimer?.cancel();
    _actionWaiting = null;
    if (entry.selects) {
      _action = null;
      _releaseVelocity = velocity;
      HapticFeedback.mediumImpact();
      entry.onTap();
      // Safety net: a parent that did not select the tab gets the lens back.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _dragging || _action != null) return;
        _releaseVelocity = 0;
        if (widget.selectedIndex != index &&
            (_position.value - widget.selectedIndex).abs() > 0.001 &&
            !_position.isAnimating) {
          _springTo(widget.selectedIndex);
        }
      });
      return;
    }
    _action = index;
    _springTo(index, velocity: velocity);
    if (_reduced || restingHere) {
      HapticFeedback.mediumImpact();
      entry.onTap();
      _startFallback(index);
      return;
    }
    HapticFeedback.selectionClick();
    _actionWaiting = index;
    _openTimer = Timer(
      LiquidGlassNavRow.actionDelayMax,
      () => _runAction(index),
    );
  }

  /// Runs the waiting action entry once (lens arrived or time is up).
  void _runAction(int index) {
    if (_actionWaiting != index) return;
    _actionWaiting = null;
    _openTimer?.cancel();
    if (!mounted || _action != index) return;
    HapticFeedback.mediumImpact();
    widget.entries[index].onTap();
    _startFallback(index);
  }

  /// An action entry whose flow did not cover the bar (a notice, a flow that
  /// is off) must not stay lit: after [LiquidGlassNavRow.actionFallback]
  /// the lens glides back to the selection.
  void _startFallback(int index) {
    _fallbackTimer?.cancel();
    _fallbackTimer = Timer(LiquidGlassNavRow.actionFallback, () {
      if (!mounted || _action != index) return;
      _action = null;
      _springTo(widget.selectedIndex);
    });
  }

  double _slotAt(double dx) =>
      (dx / _slotWidth - 0.5).clamp(0, widget.entries.length - 1).toDouble();

  void _pointerDown(PointerDownEvent event) {
    if (_reduced) return;
    setState(() => _pressed = true);
    _updateTouch();
  }

  void _pointerUp(PointerEvent event) {
    if (!mounted || !_pressed) return;
    setState(() => _pressed = false);
    _updateTouch();
  }

  void _dragStart(DragStartDetails details) {
    // With reduce motion the lens still follows the finger, 1:1 (see
    // [_follow]), with no stretch and no overshoot.
    _position.stop();
    _openTimer?.cancel();
    _action = null;
    _dragging = true;
    _lastTickSlot = _position.value.round();
    _outside = false;
    _follow(_slotAt(details.localPosition.dx));
  }

  /// True while the sliding finger is more than
  /// [LiquidGlassNavRow.cancelSlop] outside the row vertically.
  bool _outside = false;

  void _dragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final dy = details.localPosition.dy;
    final height = context.size?.height ?? 0;
    _outside =
        dy < -LiquidGlassNavRow.cancelSlop ||
        dy > height + LiquidGlassNavRow.cancelSlop;
    _follow(
      _outside
          ? widget.selectedIndex.toDouble()
          : _slotAt(details.localPosition.dx),
    );
  }

  /// A slide ends with the glass snapped to the nearest tab, which then
  /// opens like a tap (owner 2026-12-04).
  void _dragEnd(DragEndDetails details) {
    if (!_dragging) return;
    _dragging = false;
    // Carry the lens's own speed into the snap so nothing jumps.
    _stopFollow();
    // Capped so a hard flick still settles within 300 ms.
    final velocity = _reduced
        ? 0.0
        : _followVelocity.clamp(-maxReleaseVelocity, maxReleaseVelocity);
    if (_outside) {
      // Finger left the bar: cancel, back to the selected tab, open nothing.
      _outside = false;
      _action = null;
      _openTimer?.cancel();
      _springTo(widget.selectedIndex, velocity: velocity);
      return;
    }
    final index = _finger.round().clamp(0, widget.entries.length - 1);
    // Owner 2026-12-04: releasing the glass on a tab opens that tab, exactly
    // like a tap (it used to park there and open nothing).
    if (index == widget.selectedIndex) {
      _action = null;
      _springTo(index, velocity: velocity);
      return;
    }
    _commit(
      index,
      velocity: velocity,
      restingHere:
          (_position.value - index).abs() < 0.01 &&
          _followVelocity.abs() < 0.05,
    );
  }

  void _dragCancel() {
    if (!_dragging) return;
    _dragging = false;
    _stopFollow();
    _springTo(_target.round());
  }

  /// How visible the small tab [i] is: hidden under the lens (its magnified
  /// copy shows instead), fading in towards the lens edge (mockup v6).
  double _baseOpacity(int i, double centre, double lensWidth, double lift) {
    final d = ((i + 0.5) * _slotWidth - centre).abs() / (lensWidth / 2);
    final covered = ((d - 0.55) / 0.45).clamp(0.0, 1.0);
    return ui.lerpDouble(1, covered, lift.clamp(0.0, 1.0))!;
  }

  /// The whole tab row, magnified about the lens centre and shifted so the
  /// tab under the lens shows in it, bold and dark. [scaleX]/[scaleY] undo
  /// the lens's own stretch so the icons never distort.
  Widget _magnifiedRow({
    required Size lensSize,
    required double centre,
    required double scale,
    required double scaleX,
    required double scaleY,
  }) {
    final rowWidth = _slotWidth * widget.entries.length;
    final rowHeight = widget.itemHeight + widget.hitSlop * 2;
    final rowCentreY = widget.hitSlop + widget.itemHeight / 2;
    final matrix = Matrix4.identity()
      ..translateByDouble(lensSize.width / 2, lensSize.height / 2, 0, 1)
      ..scaleByDouble(scale / scaleX, scale / scaleY, 1, 1)
      ..translateByDouble(-centre, -rowCentreY, 0, 1);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: rowWidth,
          maxWidth: rowWidth,
          minHeight: rowHeight,
          maxHeight: rowHeight,
          child: Transform(
            key: const ValueKey('liquid-glass-magnified'),
            transform: matrix,
            child: Row(
              children: [
                for (final entry in widget.entries)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: widget.hitSlop),
                      child: _LensItem(entry: entry, height: widget.itemHeight),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.entries.length;
    final floating = widget.floatingFraction.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        _slotWidth = constraints.maxWidth / count;
        final pos = _position.value;
        // Stretch along the motion, squash across it (jelly), capped. Plays
        // during the slide too (the lens follows through a spring).
        final stretch = this.stretch;
        final lift = this.lift;
        final press = _pressed ? LiquidGlassNavRow.pressScale : 1.0;

        // Lens (owner 2026-12-03): 97x74 on the floating bar, about 1.4
        // tabs wide and a few pt taller than the bar; it shrinks smoothly
        // with the sheet to 84 x item height on the docked bar, where it must
        // not hang below the bar or the screen.
        final touch = this.touch;
        final lensWidth = math.min(
          ui.lerpDouble(
            ui.lerpDouble(
              LiquidGlassNavRow.lensDockedRestWidth,
              LiquidGlassNavRow.lensFloatingRest.width,
              floating,
            )!,
            ui.lerpDouble(
              LiquidGlassNavRow.lensDockedWidth,
              LiquidGlassNavRow.lensFloating.width,
              floating,
            )!,
            touch,
          )!,
          _slotWidth * 1.15,
        );
        final lensHeight = ui.lerpDouble(
          ui.lerpDouble(
            widget.itemHeight,
            LiquidGlassNavRow.lensFloatingRest.height,
            floating,
          )!,
          ui.lerpDouble(
            widget.itemHeight + 2,
            LiquidGlassNavRow.lensFloating.height,
            floating,
          )!,
          touch,
        )!;
        final lensTop = widget.hitSlop + (widget.itemHeight - lensHeight) / 2;
        // Resting capsule: the selected tab's grey pill when the bar floats;
        // smaller and lighter on the docked bar.
        final capsuleWidth = ui.lerpDouble(
          lensWidth,
          _slotWidth - 5,
          floating,
        )!;
        final capsuleHeight = ui.lerpDouble(
          widget.itemHeight - 6,
          widget.itemHeight,
          floating,
        )!;
        final capsuleColor = Color.lerp(
          const Color(0xFFF4F5F6),
          const Color(0xFFF2F2F2),
          floating,
        )!;
        final centre = (pos + 0.5) * _slotWidth;
        final magnifyNow = ui.lerpDouble(
          LiquidGlassNavRow.magnifyRest,
          LiquidGlassNavRow.magnify,
          touch,
        )!;

        return Listener(
          onPointerDown: _pointerDown,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: AnimatedScale(
            key: const ValueKey('liquid-glass-bar-scale'),
            scale: press,
            duration: MoveraDurations.micro,
            curve: Curves.easeOut,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: _dragStart,
              onHorizontalDragUpdate: _dragUpdate,
              onHorizontalDragEnd: _dragEnd,
              onHorizontalDragCancel: _dragCancel,
              // The glass is the press feedback: no grey ink splash under it.
              child: Theme(
                data: Theme.of(context).copyWith(
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: centre - capsuleWidth / 2,
                      width: capsuleWidth,
                      top:
                          widget.hitSlop +
                          (widget.itemHeight - capsuleHeight) / 2,
                      height: capsuleHeight,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (1 - lift).clamp(0.0, 1.0),
                          child: DecoratedBox(
                            key: const ValueKey('liquid-glass-capsule'),
                            decoration: BoxDecoration(
                              color: capsuleColor,
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < count; i++)
                          Expanded(
                            // Owner 2026-12-06: under the water lens only
                            // the magnified copy shows (no double text);
                            // the small tab fades out as the lens covers it.
                            child: Opacity(
                              key: ValueKey('liquid-glass-base-$i'),
                              alwaysIncludeSemantics: true,
                              opacity: _baseOpacity(
                                i,
                                centre,
                                lensWidth * (1 + stretch),
                                lift,
                              ),
                              child: PremiumBottomNavItem(
                                iconAsset: widget.entries[i].iconAsset,
                                tintIcon: widget.entries[i].tintIcon,
                                label: widget.entries[i].label,
                                active: (pos - i).abs() < 0.5,
                                floatingFraction: widget.floatingFraction,
                                hitSlop: widget.hitSlop,
                                drawActiveBackground: false,
                                onTap: () => _select(i),
                              ),
                            ),
                          ),
                      ],
                    ),
                    // Owner 2026-12-06 (water lens): the nearly clear lens is
                    // painted OVER the tabs and shows the tab under it
                    // magnified; it takes no taps (the tabs below do).
                    Positioned(
                      left: centre - lensWidth / 2,
                      width: lensWidth,
                      top: lensTop,
                      height: lensHeight,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: lift,
                          duration: MoveraDurations.micro,
                          child: Transform.scale(
                            key: const ValueKey('liquid-glass-stretch'),
                            scaleX: (1 + stretch) * (0.92 + 0.08 * lift),
                            scaleY: (1 - stretch * 0.5) * (0.92 + 0.08 * lift),
                            child: _GlassLens(
                              key: const ValueKey('liquid-glass-lens'),
                              radius: lensHeight / 2,
                              // Owner 2026-11-02: the same glass with the
                              // sheet open as with it down.
                              strength: kGlassAlways ? 0 : 1 - floating,
                              water: widget.waterGlass,
                              content: _magnifiedRow(
                                lensSize: Size(lensWidth, lensHeight),
                                centre: centre,
                                scale: magnifyNow,
                                scaleX: (1 + stretch) * (0.92 + 0.08 * lift),
                                scaleY:
                                    (1 - stretch * 0.5) * (0.92 + 0.08 * lift),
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
          ),
        );
      },
    );
  }
}

/// The clear glass bubble: a light blur, a bright rim, a faint rainbow edge
/// and a soft shadow, drawn over the tabs. [strength] (0 on the floating bar,
/// 1 on the docked bar) adds a little tint and shadow so it reads on white.
/// Owner 2026-11-02: the glass bubble is 10% lighter ("10% less blur");
/// set back to 1.0 to return to the previous look.
const double kGlassFrost = 0.9;

/// Owner 2026-11-02: the glass bubble always shows on the selected tab, as
/// when touched. Set to false to return to the grey resting pill.
const bool kGlassAlways = true;

class _GlassLens extends StatelessWidget {
  const _GlassLens({
    super.key,
    required this.strength,
    this.radius = 28,
    this.content,
    this.water = false,
  });

  final double strength;

  /// [LiquidGlassNavRow.waterGlass].
  final bool water;

  /// Corner radius: half the lens height, so the lens is fully round.
  final double radius;

  /// What the lens shows inside it: the tab under it, magnified.
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(this.radius);
    final tint = ui.lerpDouble(0.0, 0.12, strength)!;
    return CustomPaint(
      key: const ValueKey('liquid-glass-shadow'),
      // Owner 2026-12-06 (water, mockup v6): a light shadow only, painted
      // OUTSIDE the lens so the clear water does not turn grey. Before:
      // black 0.16 blur 16 y 6 + black 0.10 blur 3 y 1.
      painter: _OuterShadow(
        radius: this.radius,
        rim: false,
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: ui.lerpDouble(0.07, 0.14, strength)!,
            ),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        // No backdrop blur: Home keeps the map free of backdrop filters.
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            // Owner 2026-12-06: nearly clear, like water (was a near-opaque
            // soft-grey frosted fill: 0xFFEEEFF1 / 0xFFE6E7EA / 0xFFE3E4E8).
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: (0.06 + tint) * kGlassFrost),
                Colors.white.withValues(alpha: (0.06 + tint) * kGlassFrost),
                const Color(
                  0xFF788CA0,
                ).withValues(alpha: (0.05 + tint) * kGlassFrost),
              ],
              stops: const [0, 0.7, 1],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (water) ..._waterLayers(),
              ?content,
              // Soft, thin inner light edge (the water's meniscus), which
              // also stands in for the refraction at the lens edge.
              CustomPaint(
                key: const ValueKey('liquid-glass-inner-light'),
                painter: _InnerLight(radius: this.radius),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.9),
                    width: 1,
                  ),
                ),
                child: CustomPaint(
                  painter: _RainbowRim(radius: this.radius),
                  // A faint highlight along the top.
                  child: DecoratedBox(
                    key: const ValueKey('liquid-glass-highlight'),
                    decoration: BoxDecoration(
                      borderRadius: radius,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [
                          Colors.white.withValues(alpha: 0.2),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Water glass (Android prototype, owner 2026-12-07). Three layers under
/// the magnified tab: the backdrop magnified 1.12x (the water bulge), a rim
/// band where it bends harder (1.3x, the edge refraction), and a 3D shade
/// that sits inside the bubble (light from the top, a soft dark lip at the
/// bottom). Backdrop filters only here: the lens is small, the map is not.
List<Widget> _waterLayers() => [
  const _Bend(scale: 1.12, blur: 0.6),
  ClipPath(
    clipper: _RimClip(width: 5),
    child: const _Bend(scale: 1.3, blur: 1.2),
  ),
  const IgnorePointer(
    child: CustomPaint(
      key: ValueKey('liquid-glass-water-3d'),
      painter: _Water3D(),
    ),
  ),
];

/// Magnifies the backdrop about the lens centre.
class _Bend extends StatelessWidget {
  const _Bend({required this.scale, required this.blur});

  final double scale;
  final double blur;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cx = c.maxWidth / 2, cy = c.maxHeight / 2;
        final m = Matrix4.identity()
          ..translateByDouble(cx, cy, 0, 1)
          ..scaleByDouble(scale, scale, 1, 1)
          ..translateByDouble(-cx, -cy, 0, 1);
        return BackdropFilter(
          key: const ValueKey('liquid-glass-water-bend'),
          filter: ui.ImageFilter.compose(
            outer: ui.ImageFilter.matrix(m.storage),
            inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

/// A band [width] wide just inside the rounded edge.
class _RimClip extends CustomClipper<Path> {
  _RimClip({required this.width});

  final double width;

  @override
  Path getClip(Size size) {
    final r = size.height / 2;
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(r),
    );
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(outer.deflate(width));
  }

  @override
  bool shouldReclip(_RimClip oldClipper) => oldClipper.width != width;
}

/// The light 3D look inside the bubble: a bright arc along the top, a faint
/// dark lip along the bottom, both inside the edge.
class _Water3D extends CustomPainter {
  const _Water3D();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r));
    canvas.save();
    canvas.clipRRect(rr);
    final rect = Offset.zero & size;
    canvas.drawRRect(
      rr.deflate(1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.95),
            Colors.white.withValues(alpha: 0.0),
            const Color(0xFF34404C).withValues(alpha: 0.0),
            const Color(0xFF34404C).withValues(alpha: 0.16),
          ],
          stops: const [0, 0.4, 0.65, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Water3D oldDelegate) => false;
}

/// A soft white glow just inside the lens edge (mockup v6: inset 10 px,
/// white 0.55), fading towards the middle so the centre stays clear.
class _InnerLight extends CustomPainter {
  const _InnerLight({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1),
      Radius.circular(math.max(0, radius - 1)),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(_InnerLight oldDelegate) => oldDelegate.radius != radius;
}

/// One tab as drawn magnified inside the lens: the same layout as
/// [PremiumBottomNavItem], bold and dark ([LiquidGlassNavRow.lensInk]). Its
/// label is a [RichText], so finders for the tab's [Text] see only the tab.
class _LensItem extends StatelessWidget {
  const _LensItem({required this.entry, required this.height});

  final LiquidGlassNavEntry entry;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: SizedBox(
              height: ResSize.h * 30,
              width: ResSize.w * 30,
              child: Center(
                child: AppIconAsset(
                  entry.iconAsset,
                  size: ResSize.w * 22,
                  color: entry.tintIcon ? LiquidGlassNavRow.lensInk : null,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: ResSize.w * 2),
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              textScaler: MediaQuery.textScalerOf(context),
              text: TextSpan(
                text: entry.label,
                style: DefaultTextStyle.of(context).style.copyWith(
                  color: LiquidGlassNavRow.lensInk,
                  fontSize: ResSize.setSp(9.5),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The faint rainbow edge of the glass (owner 2026-12-04: keep it as is).
@visibleForTesting
const List<Color> kGlassRimColors = [
  Color(0x00FFFFFF),
  Color(0x5500C2FF),
  Color(0x55FF4FD8),
  Color(0x55FFD24F),
  Color(0x00FFFFFF),
  Color(0x4400C2FF),
  Color(0x00FFFFFF),
];

class _RainbowRim extends CustomPainter {
  const _RainbowRim({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = SweepGradient(colors: kGlassRimColors).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.2), Radius.circular(radius - 1)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_RainbowRim oldDelegate) => oldDelegate.radius != radius;
}

/// The floating tab bar's pill (owner 2026-12-03, "Soft, like this"): a
/// little transparent (a 55% white tint) and 3D: a highlight along the top inside, a slight shade at
/// the bottom, a white inner rim and a light outer rim, and two shadows
/// (tight: blur 6, y 2; wide: blur 36, y 14). Only the background is
/// clipped, so the glass lens may still reach past the bar's edge.
class FrostedTabBarSurface extends StatelessWidget {
  const FrostedTabBarSurface({
    super.key,
    required this.child,
    this.radius = 32,
    this.padding = EdgeInsets.zero,
    this.waterGlass = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Android glass (owner 2026-12-07): the pill frosts and shows what is
  /// behind it (a light backdrop blur, a clearer fill) like the iOS 26 bar.
  final bool waterGlass;

  /// White tint of the pill.
  static const double tint = 0.55;

  /// Tight + wide shadow, painted outside the pill only.
  static final List<BoxShadow> shadows = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.08),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.12),
      blurRadius: 36,
      offset: const Offset(0, 14),
    ),
  ];

  double get _tint => waterGlass ? 0.4 : tint;

  Widget _maybeFrost(Widget fill) => !waterGlass
      ? fill
      : BackdropFilter(
          key: const ValueKey('frosted-tab-bar-water'),
          filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: fill,
        );

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return CustomPaint(
      key: const ValueKey('frosted-tab-bar-shadow'),
      // Shadows only OUTSIDE the pill, so the 55% fill reads white rather
      // than grey (the shadow does not show through it).
      painter: _OuterShadow(radius: radius, shadows: shadows),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: shape,
              child: _maybeFrost(
                DecoratedBox(
                  key: const ValueKey('frosted-tab-bar-fill'),
                  decoration: BoxDecoration(
                    borderRadius: shape,
                    // 55% white; brighter at the top (inner highlight),
                    // slightly shaded at the bottom.
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.3, 0.75, 1],
                      colors: [
                        Colors.white.withValues(alpha: 0.85),
                        Colors.white.withValues(alpha: _tint),
                        Colors.white.withValues(alpha: _tint),
                        const Color(0xFFE9EDF0).withValues(alpha: _tint + 0.1),
                      ],
                    ),
                  ),
                  child: DecoratedBox(
                    // White inner rim.
                    decoration: BoxDecoration(
                      borderRadius: shape,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.8),
                        width: 1,
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class _OuterShadow extends CustomPainter {
  const _OuterShadow({
    required this.radius,
    required this.shadows,
    this.rim = true,
  });

  final double radius;
  final List<BoxShadow> shadows;

  /// Whether the light outer rim is drawn too (the bar; not the lens).
  final bool rim;

  @override
  void paint(Canvas canvas, Size size) {
    final pill = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(120))
      ..addRRect(pill);
    canvas.save();
    canvas.clipPath(outside);
    for (final shadow in shadows) {
      canvas.drawRRect(pill.shift(shadow.offset), shadow.toPaint());
    }
    canvas.restore();
    if (!rim) return;
    // Light outer rim.
    canvas.drawRRect(
      pill.deflate(0.3),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = const Color(0xFF1D252C).withValues(alpha: 0.06),
    );
  }

  @override
  bool shouldRepaint(_OuterShadow oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.rim != rim ||
      !listEquals(oldDelegate.shadows, shadows);
}
