import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

/// Pull up at the end (owner 2026-12-25, film pull-up-end-6-ressort-small):
/// at the end of a vertical list the finger pulls the content further up,
/// with growing resistance. In the free room a small ring fills, with a
/// spring that stretches inside it; at the maximum it all goes back by
/// itself. It does nothing else.
///
/// Put around every scroll view by MoveraScrollBehavior. The scroll position
/// never passes its end: only the picture of the content moves, so nothing
/// that reads the position sees anything new, and the top end is untouched.
class PullEnd extends StatefulWidget {
  const PullEnd({
    super.key,
    required this.scrollable,
    required this.direction,
    required this.child,
  });

  final ScrollableState scrollable;
  final AxisDirection direction;
  final Widget child;

  /// Lists lower than this are left out: the pull is as high as they are.
  static const double leastHeight = 160;

  /// True while a finger drags a list (not a sheet by its head). A sheet at
  /// its highest stop then gives the rest of the pull to the list.
  static bool contentDrag = false;

  /// The pull of the scroll view around [context], for a part that stands
  /// still while the content moves.
  static PullEndLook? lookOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PullEndAround>()?.state._look;

  @override
  State<PullEnd> createState() => _PullEndState();
}

/// A short page: it fills its room, so that the pull at its end works on the
/// whole page. [middle]: the content stands in the middle of the room.
class PullEndRoom extends StatelessWidget {
  const PullEndRoom({super.key, required this.child}) : middle = false;
  const PullEndRoom.middle({super.key, required this.child}) : middle = true;

  final Widget child;
  final bool middle;

  @override
  Widget build(BuildContext context) => middle
      ? LayoutBuilder(
          builder: (context, room) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: room.maxHeight),
              child: Center(child: child),
            ),
          ),
        )
      : SizedBox.expand(child: child);
}

/// How much of the screen's bottom a floating bar covers: the ring stands
/// above it.
class PullEndFloor extends InheritedWidget {
  const PullEndFloor({
    super.key,
    this.height = 0,
    this.fullyOpen,
    required super.child,
  });

  final double height;

  /// For a sheet that moves by its own drag: false while it can still open
  /// further. It opens first, the pull comes after.
  final bool Function()? fullyOpen;

  @override
  bool updateShouldNotify(PullEndFloor oldWidget) => height != oldWidget.height;
}

/// The film's numbers. Its phone is 480 wide for 402 points.
abstract final class PullEndNumbers {
  static const double film = 402 / 480;

  /// The content's way up for the finger's way past the end.
  static double pull(double finger) =>
      172 * film * (1 - math.exp(-finger / (185 * film)));

  static double finger(double pull) =>
      -185 * film * math.log(1 - pull / (172 * film));

  /// Here the ring is full.
  static const double full = 140 * film;

  static double fill(double pull) =>
      clampDouble((pull / film - 34) / 106, 0, 1);

  static double opacity(double pull) =>
      clampDouble((pull / film - 18) / 26, 0, 1);

  /// The ring's middle above the bottom.
  static double height(double pull) =>
      (math.min(pull / film, 175) * .62 - 1) * film;

  /// The small vibrations while it fills.
  static const List<double> steps = [.25, .5, .75];

  /// At the maximum it rests this long, in seconds.
  static const double rest = .15;

  /// The way back, [t] seconds long so far, from [pull].
  static double back(double pull, double t) =>
      t >= 1 ? 0 : pull * math.exp(-7 * t) * math.cos(7 * t);
}

/// What is drawn now.
class PullEndLook extends ChangeNotifier {
  /// How far the content stands above its place; a little below zero on the
  /// way back.
  double pull = 0;

  /// Seconds since the maximum; -1: not reached.
  double since = -1;

  /// The lowest free line of the screen; the ring stands above it.
  double floor = double.infinity;

  void set(double pull, double since) {
    if (pull == this.pull && since == this.since) return;
    this.pull = pull;
    this.since = since;
    notifyListeners();
  }
}

class _PullEndAround extends InheritedWidget {
  const _PullEndAround({required this.state, required super.child});

  final _PullEndState state;

  @override
  bool updateShouldNotify(_PullEndAround oldWidget) => false;
}

class _PullEndState extends State<PullEnd> with SingleTickerProviderStateMixin {
  final _look = PullEndLook();
  Ticker? _back;

  /// The finger's way past the end.
  double _finger = 0;

  /// This finger reached the maximum (or lifted): no further pull from it.
  bool _spent = true;
  bool _full = false;
  int _step = 0;
  double _from = 0;

  ScrollPosition get _position => widget.scrollable.position;
  bool get _down => widget.direction == AxisDirection.down;

  /// Not for a wheel, a pager, a list that never scrolls or a very low one.
  bool get _pulls {
    final position = _position;
    return position.physics.allowUserScrolling &&
        position is! FixedExtentMetrics &&
        position is! PageMetrics &&
        position.hasViewportDimension &&
        position.viewportDimension >= PullEnd.leastHeight &&
        (context
                .getInheritedWidgetOfExactType<PullEndFloor>()
                ?.fullyOpen
                ?.call() ??
            true);
  }

  /// A page that does not fill the screen takes no drag of its own. Inside
  /// another scroll view the outer one has the pull.
  bool get _short {
    if (!_pulls || _position.physics.shouldAcceptUserOffset(_position)) {
      return false;
    }
    var around = context.getInheritedWidgetOfExactType<_PullEndAround>();
    while (around != null) {
      if (around.state._pulls) return false;
      around = around.state.context
          .getInheritedWidgetOfExactType<_PullEndAround>();
    }
    return true;
  }

  @override
  void dispose() {
    PullEnd.contentDrag = false;
    _back?.dispose();
    _look.dispose();
    super.dispose();
  }

  bool _onNotification(Notification n) {
    switch (n) {
      case OverscrollIndicatorNotification(depth: 0):
        // Android's own stretch: at the top as before, not at this end.
        if (n.leading != _down && _pulls) n.disallowIndicator();
      case ScrollStartNotification(depth: 0, dragDetails: _?):
        PullEnd.contentDrag = true;
        _begin();
      case OverscrollNotification(depth: 0, dragDetails: _?):
        if (_pulls) _move(_down ? n.overscroll : -n.overscroll);
      case ScrollUpdateNotification(
        depth: 0,
        dragDetails: _?,
        :final scrollDelta?,
      ):
        final away = _down ? -scrollDelta : scrollDelta;
        if (!_spent && _finger > 0 && away > 0) {
          // The pull is undone first; the list waits at its end meanwhile.
          final undone = math.min(away, _finger);
          _position.correctPixels(
            _position.pixels + (_down ? undone : -undone),
          );
          _move(-undone);
        }
      case ScrollEndNotification(depth: 0):
        _lift();
    }
    return false;
  }

  void _begin() {
    _spent = false;
    _finger = 0;
    _step = 0;
  }

  void _move(double way) {
    if (_spent || way == 0) return;
    if (_back?.isActive ?? false) {
      // A new touch takes the content where it is.
      _back!.stop();
      _finger = PullEndNumbers.finger(math.max(0, _look.pull));
      _full = false;
    }
    _finger = math.max(0, _finger + way);
    final pull = PullEndNumbers.pull(_finger);
    final fill = PullEndNumbers.fill(pull);
    while (_step < PullEndNumbers.steps.length &&
        fill >= PullEndNumbers.steps[_step]) {
      _step++;
      HapticFeedback.lightImpact();
    }
    // Read now and not listened to: at rest a list knows nothing of this.
    final media = context.getInheritedWidgetOfExactType<MediaQuery>()?.data;
    final still = media?.disableAnimations ?? false;
    if (media != null) {
      final bar = context.getInheritedWidgetOfExactType<PullEndFloor>();
      _look.floor =
          media.size.height -
          math.max(bar?.height ?? 0, media.viewInsets.bottom);
    }
    if (!still) _look.set(pull, -1);
    if (pull < PullEndNumbers.full) return;
    HapticFeedback.mediumImpact();
    _spent = true;
    if (!still) _goBack(full: true);
  }

  void _lift() {
    PullEnd.contentDrag = false;
    // The page can go away under the finger.
    if (_spent || !mounted) return;
    _spent = true;
    if (_look.pull > 0 && !(_back?.isActive ?? false)) _goBack(full: false);
  }

  void _goBack({required bool full}) {
    _full = full;
    _from = _look.pull;
    (_back ??= createTicker(_tick)).start();
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final back = _full ? t - PullEndNumbers.rest : t;
    if (back >= 1) {
      _back!.stop();
      _look.set(0, -1);
      return;
    }
    _look.set(
      back <= 0 ? _from : PullEndNumbers.back(_from, back),
      _full ? t : -1,
    );
  }

  @override
  Widget build(BuildContext context) => _PullEndAround(
    state: this,
    child: NotificationListener<Notification>(
      onNotification: _onNotification,
      child: Listener(
        onPointerUp: (_) => _lift(),
        onPointerCancel: (_) => _lift(),
        child: RawGestureDetector(
          excludeFromSemantics: true,
          gestures: {
            _PullUpRecognizer:
                GestureRecognizerFactoryWithHandlers<_PullUpRecognizer>(
                  () => _PullUpRecognizer(
                    this,
                    ScrollConfiguration.of(context).dragDevices,
                  ),
                  (recognizer) => recognizer
                    ..onStart = ((_) => _begin())
                    ..onUpdate = ((d) => _move(-d.delta.dy))
                    ..onEnd = ((_) => _lift())
                    ..onCancel = _lift
                    ..gestureSettings = MediaQuery.maybeGestureSettingsOf(
                      context,
                    ),
                ),
          },
          child: _PullEndPicture(look: _look, child: widget.child),
        ),
      ),
    ),
  );
}

/// On a page that does not fill the screen. It wins only when the finger
/// goes up, so a pull down still closes the sheet around it.
class _PullUpRecognizer extends VerticalDragGestureRecognizer {
  _PullUpRecognizer(this._state, Set<PointerDeviceKind> devices)
    : super(supportedDevices: devices) {
    onlyAcceptDragOnThreshold = true;
  }

  final _PullEndState _state;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _state._short && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved < 0 &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}

class _PullEndPicture extends SingleChildRenderObjectWidget {
  const _PullEndPicture({required this.look, required super.child});

  final PullEndLook look;

  @override
  RenderPullEnd createRenderObject(BuildContext context) => RenderPullEnd(look);
}

/// Draws the content where the pull holds it, and the ring under it. At rest
/// it draws its child and nothing else.
class RenderPullEnd extends RenderProxyBox {
  RenderPullEnd(this.look);

  final PullEndLook look;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    look.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    look.removeListener(markNeedsPaint);
    super.detach();
  }

  /// Up by the pull. The small swing past zero stretches the content from
  /// its top edge: the end swings, the top stands still.
  Matrix4 get _shift {
    final pull = look.pull;
    if (pull >= 0 || size.isEmpty) {
      return Matrix4.translationValues(0, -pull, 0);
    }
    return Matrix4.diagonal3Values(1, 1 - pull / size.height, 1);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (look.pull != 0) transform.multiply(_shift);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (look.pull == 0) {
      return super.hitTestChildren(result, position: position);
    }
    return result.addWithPaintTransform(
      transform: _shift,
      position: position,
      hitTest: (result, at) => super.hitTestChildren(result, position: at),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (look.pull == 0) {
      super.paint(context, offset);
      return;
    }
    // Nothing goes above the scroll view's top.
    context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(-1000, 0, size.width + 1000, size.height + 1000),
      (context, offset) =>
          context.pushTransform(needsCompositing, offset, _shift, super.paint),
    );
    paintRing(context.canvas, offset);
  }

  void paintRing(Canvas canvas, Offset offset) {
    final pull = look.pull;
    final opacity = PullEndNumbers.opacity(pull);
    if (opacity == 0) return;
    final fill = PullEndNumbers.fill(pull);
    final since = look.since;
    final pop = since >= 0 && since < .32
        ? math.sin(since / .32 * math.pi)
        : 0.0;
    final scale = PullEndNumbers.film * .56 * (.72 + .28 * fill + .13 * pop);
    // A list can go on behind a bar, or under the screen's edge.
    final bottom = localToGlobal(Offset(0, size.height)).dy;
    final covered = math.max(0.0, bottom - look.floor);
    canvas
      ..save()
      ..translate(
        offset.dx + size.width / 2,
        offset.dy + size.height - covered - PullEndNumbers.height(pull),
      )
      ..scale(scale);
    const box = Rect.fromLTRB(-75, -39, 75, 39);
    if (opacity < 1) {
      canvas.saveLayer(box, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }
    PullEndSpring.paintRing(canvas, fill);
    canvas
      ..save()
      ..rotate(pop * math.sin(since * 60) * 5 * math.pi / 180);
    PullEndSpring.paintSpring(
      canvas,
      fill,
      since >= 0 ? 4 * math.exp(-5 * since) * math.sin(since * 42) : 0,
    );
    canvas.restore();
    if (since >= 0 && since < .45) {
      PullEndSpring.paintArcs(canvas, 1 - since / .45);
    }
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }
}

/// The film's drawing, in its own points, around the middle of the ring.
abstract final class PullEndSpring {
  static const Color blue = Color(0xFF2E90FA);
  static const Color _behind = Color(0xFF1B62B5);
  static const Color _light = Color(0xFFCFE7FF);
  static const Color _track = Color(0xFFE6E9F0);

  static Paint _line(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  static void paintRing(Canvas canvas, double fill) {
    canvas
      ..drawCircle(Offset.zero, 34, Paint()..color = const Color(0xFFFFFFFF))
      ..drawCircle(Offset.zero, 34, _line(_track, 5));
    if (fill > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 34),
        -math.pi / 2,
        2 * math.pi * fill,
        false,
        _line(blue, 5),
      );
    }
  }

  /// Three turns; [fill] stretches them, [swing] is the trembling after the
  /// maximum.
  static void paintSpring(Canvas canvas, double fill, double swing) {
    const turns = 3;
    const turn = 2 * math.pi;
    final height = 8 + 25 * fill + swing;
    final tilt = 2 + 1.9 * fill;
    Offset at(double t) => Offset(
      14.5 * math.cos(t),
      -height / 2 +
          height * (t - math.pi) / (turns * turn) +
          tilt * math.sin(t),
    );
    Path parts(double from, double to) {
      final path = Path();
      for (var n = 0; n < turns; n++) {
        for (var i = 0; i <= 20; i++) {
          final p = at(lerpDouble((n + from) * turn, (n + to) * turn, i / 20)!);
          if (i == 0) path.moveTo(p.dx, p.dy);
          path.lineTo(p.dx, p.dy);
        }
      }
      return path;
    }

    canvas
      ..drawPath(parts(.5, 1), _line(_behind, 3.4))
      ..drawPath(parts(1, 1.5), _line(blue, 4))
      ..drawPath(
        parts(1.17, 1.36).shift(const Offset(0, -.6)),
        _line(_light, 1.2),
      );
  }

  /// Two small arcs on each side, at the maximum.
  static void paintArcs(Canvas canvas, double opacity) {
    final paint = _line(blue.withValues(alpha: opacity), 4);
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..drawPath(
          Path()
            ..moveTo(53 * side, -14)
            ..relativeQuadraticBezierTo(9 * side, 14, 0, 28),
          paint,
        )
        ..drawPath(
          Path()
            ..moveTo(67 * side, -21)
            ..relativeQuadraticBezierTo(14 * side, 21, 0, 42),
          paint,
        );
    }
  }
}
