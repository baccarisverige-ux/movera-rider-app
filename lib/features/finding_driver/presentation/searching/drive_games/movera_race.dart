import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_core.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_painters.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-12-03: "Movera Race", the one Movera Park game (mockup game 1,
/// lane switch), played INSIDE the 4th card of the searching card stack.
/// Silent; the best score stays on this phone.
///
/// The screen owns a [MoveraRaceController] (it outlives the card widget so
/// a round survives the card being rebuilt). Tapping Spela on the card calls
/// [MoveraRaceController.openGame]; [moveraRaceCardContent] then gives the
/// stack the game over the card ([MoveraRaceInCard]).
class MoveraRaceController extends ChangeNotifier {
  MoveraRaceController({math.Random? random})
    : engine = FilbyteEngine(random: random) {
    engine.addListener(_onEngine);
  }

  static const bestKey = 'race';

  final FilbyteEngine engine;

  /// True only while a round plays: this game's card stack swipeBlocked.
  /// One per game (a stack of another screen never hears it).
  final ValueNotifier<bool> capturing = ValueNotifier<bool>(false);
  bool _open = false;
  bool _disposed = false;
  int _best = 0;
  DriveRoundPhase _phase = DriveRoundPhase.ready;

  /// True while the card shows the game instead of its picture and text.
  bool get open => _open;
  int get best => _best;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Opens the game in the card. [frontIsGame] is the card stack's front
  /// card being the game card: a Spela tap during auto-advance on another
  /// card does not open it.
  void openGame({required bool frontIsGame}) {
    if (_open || !frontIsGame) return;
    _open = true;
    engine.phase = DriveRoundPhase.ready;
    _phase = DriveRoundPhase.ready;
    _notify();
    DriveGameBest.read(bestKey).then((b) {
      _best = b;
      if (_open) _notify();
    });
  }

  /// Back to the card (a driver accepted, the close button, a card swipe).
  void close() {
    if (!_open) return;
    _open = false;
    engine.phase = DriveRoundPhase.ready;
    _phase = DriveRoundPhase.ready;
    capturing.value = false;
    _notify();
  }

  void start() => engine.start();

  void _onEngine() {
    if (engine.phase == _phase) return;
    _phase = engine.phase;
    capturing.value = _open && _phase == DriveRoundPhase.playing;
    if (_phase == DriveRoundPhase.over) {
      DriveGameBest.offer(bestKey, engine.coins).then((b) {
        _best = b;
        _notify();
      });
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    engine.removeListener(_onEngine);
    engine.dispose();
    // No write here: a write during unmount would rebuild a stack while the
    // tree is locked. The stack drops its listener when it goes.
    capturing.dispose();
    super.dispose();
  }
}

/// True when the stack under [stackKey] shows the game card in front.
bool moveraRaceFrontIsGame(GlobalKey stackKey, List<String> ids) {
  final state = _findStack(stackKey);
  if (state == null) return false;
  // At rest only: while a change runs (auto-advance, spring) index still
  // names the card that is leaving.
  if (!state.atRest) return false;
  final i = state.index;
  return i >= 0 && i < ids.length && ids[i] == 'game';
}

SearchingCardStackState? _findStack(GlobalKey key) {
  final ctx = key.currentContext;
  if (ctx == null) return null;
  if (ctx is StatefulElement && ctx.state is SearchingCardStackState) {
    return ctx.state as SearchingCardStackState;
  }
  SearchingCardStackState? found;
  void visit(Element e) {
    if (found != null) return;
    if (e is StatefulElement && e.state is SearchingCardStackState) {
      found = e.state as SearchingCardStackState;
      return;
    }
    e.visitChildren(visit);
  }

  (ctx as Element).visitChildren(visit);
  return found;
}

/// The searching card stack with Movera Race laid INSIDE its game card:
/// while the game is open it covers the front card exactly (its real rect,
/// read from the stack after layout), so the card's picture and text become
/// the game.
///
/// Gestures: the game layer lets every touch through to the cards too.
/// Before the start and after game over the cards' own left/right swipe
/// works from ANY point of the card (the game closes as the swipe starts);
/// while a round plays the stack is blocked (swipeBlocked =
/// [MoveraRaceController.capturing]) and the game steers from any point.
/// Vertical drags are taken by neither: the sheet moves.
class MoveraRaceInCard extends StatefulWidget {
  const MoveraRaceInCard({
    super.key,
    required this.race,
    required this.stackKey,
    required this.stack,
    this.cardHeight = 360,
  });

  final MoveraRaceController race;

  /// Tests: whether the last paint of an open game found the front card
  /// (false = the game was not drawn that frame).
  @visibleForTesting
  static bool debugLastPaintFoundCard = false;

  /// The stack's cardHeight (its cards are full width, this tall).
  final double cardHeight;

  /// A key at or above the SearchingCardStack (e.g. the sheet's measuring
  /// KeyedSubtree): the stack's state is found under it.
  final GlobalKey stackKey;

  /// The SearchingCardStack (built with swipeBlocked:
  /// race.capturing).
  final Widget stack;

  @override
  State<MoveraRaceInCard> createState() => _MoveraRaceInCardState();
}

class _MoveraRaceInCardState extends State<MoveraRaceInCard> {
  final GlobalKey _self = GlobalKey();

  /// Ticks on every frame the cards move: the game re-lays itself over the
  /// front card in that same frame.
  final _Relayout _relayout = _Relayout();
  Animation<double>? _motion;
  Offset? _down;

  @override
  void initState() {
    super.initState();
    widget.race.addListener(_onRace);
  }

  @override
  void didUpdateWidget(covariant MoveraRaceInCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.race != widget.race) {
      oldWidget.race.removeListener(_onRace);
      widget.race.addListener(_onRace);
    }
  }

  @override
  void dispose() {
    widget.race.removeListener(_onRace);
    _motion?.removeListener(_relayout.tick);
    _relayout.dispose();
    super.dispose();
  }

  void _onRace() {
    if (!mounted) return;
    if (widget.race.open) {
      final stack = _findStack(widget.stackKey);
      stack?.stopAuto();
      _follow(stack?.motion);
    } else {
      _follow(null);
    }
    setState(() {});
  }

  void _follow(Animation<double>? motion) {
    if (identical(motion, _motion)) return;
    _motion?.removeListener(_relayout.tick);
    _motion = motion?..addListener(_relayout.tick);
  }

  /// The hit-testable (front) game card's render box (no size read: this
  /// runs while painting the game).
  RenderBox? _findCard() {
    final ctx = _self.currentContext;
    if (ctx == null) return null;
    final root = ctx.findRenderObject();
    RenderBox? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.key == const ValueKey('searching-card-game')) {
        final ro = e.renderObject;
        if (ro is RenderBox && ro.attached && !_ignored(ro, root)) found = ro;
        return;
      }
      e.visitChildren(visit);
    }

    (ctx as Element).visitChildren(visit);
    return found;
  }

  /// Whether the cards' own layering ignores [ro] (a copy behind or the one
  /// leaving). The walk stops at this widget's [root]: an ancestor outside,
  /// such as a scroll view ignoring pointers while it scrolls, says nothing
  /// about which card is in front.
  static bool _ignored(RenderObject ro, RenderObject? root) {
    RenderObject? p = ro.parent;
    while (p != null && !identical(p, root)) {
      if (p is RenderIgnorePointer && p.ignoring) return true;
      if (p is RenderAbsorbPointer && p.absorbing) return true;
      p = p.parent;
    }
    return false;
  }

  /// Idle: a mostly horizontal move past the touch slop closes the game,
  /// so the real card is the one that follows the finger.
  void _onMove(PointerMoveEvent e) {
    final d = _down;
    if (d == null || !widget.race.open) return;
    if (widget.race.engine.phase == DriveRoundPhase.playing) return;
    final m = e.position - d;
    if (m.dx.abs() > kTouchSlop && m.dx.abs() > m.dy.abs()) {
      _down = null;
      widget.race.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.race.open;
    if (open && _motion == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.race.open) {
          _follow(_findStack(widget.stackKey)?.motion);
        }
      });
    }
    return Stack(
      key: _self,
      children: [
        widget.stack,
        if (open)
          Positioned.fill(
            key: const ValueKey('race-in-card'),
            child: _FollowCard(
              findCard: _findCard,
              cardHeight: widget.cardHeight,
              relayout: _relayout,
              child: Listener(
                // Only a touch that starts while no round plays can close
                // the game (a steering swipe still in flight when the car
                // crashes must not).
                onPointerDown: (e) =>
                    _down = widget.race.engine.phase == DriveRoundPhase.playing
                    ? null
                    : e.position,
                onPointerMove: _onMove,
                onPointerUp: (_) => _down = null,
                onPointerCancel: (_) => _down = null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: MoveraRace(controller: widget.race),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Relayout extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// Paints its child exactly over the front game card: the card's full
/// paint transform (position, scale) is read while painting, so the game
/// moves with the card in the same frame; [relayout] repaints it on every
/// frame the cards move. Its size is the card's (full width x cardHeight).
/// Hit tests its child but reports "not hit" to the parent Stack, so the
/// card stack under it also receives the touch (its swipe recognizer joins
/// the arena).
class _FollowCard extends SingleChildRenderObjectWidget {
  const _FollowCard({
    required this.findCard,
    required this.cardHeight,
    required this.relayout,
    required super.child,
  });

  final RenderBox? Function() findCard;
  final double cardHeight;
  final Listenable relayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFollowCard(findCard, cardHeight, relayout);

  @override
  void updateRenderObject(BuildContext context, _RenderFollowCard r) {
    r
      ..findCard = findCard
      ..cardHeight = cardHeight
      ..relayout = relayout;
  }
}

class _RenderFollowCard extends RenderProxyBox {
  _RenderFollowCard(this.findCard, this._cardHeight, this._relayout);

  RenderBox? Function() findCard;
  Listenable _relayout;
  double _cardHeight;
  Matrix4? _m;

  set cardHeight(double v) {
    if (v == _cardHeight) return;
    _cardHeight = v;
    markNeedsLayout();
  }

  set relayout(Listenable v) {
    if (identical(v, _relayout)) return;
    if (attached) {
      _relayout.removeListener(markNeedsPaint);
      v.addListener(markNeedsPaint);
    }
    _relayout = v;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _relayout.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _relayout.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void performLayout() {
    size = constraints.biggest;
    child?.layout(
      BoxConstraints.tight(Size(constraints.maxWidth, _cardHeight)),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final card = findCard();
    final p = parent;
    if (child == null || card == null || p == null) {
      _m = null;
      MoveraRaceInCard.debugLastPaintFoundCard = false;
      return;
    }
    MoveraRaceInCard.debugLastPaintFoundCard = true;
    final m = card.getTransformTo(p);
    _m = m;
    layer = context.pushTransform(
      needsCompositing,
      offset,
      m,
      (c, o) => c.paintChild(child!, o),
      oldLayer: layer is TransformLayer ? layer! as TransformLayer : null,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final m = _m;
    if (m != null) transform.multiply(m);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final m = _m;
    if (m == null || child == null) return false;
    final hit = result.addWithPaintTransform(
      transform: m,
      position: position,
      hitTest: (r, p) =>
          child!.size.contains(p) && child!.hitTest(r, position: p),
    );
    if (hit) result.add(BoxHitTestEntry(this, position));
    return false;
  }
}

class MoveraRace extends StatefulWidget {
  const MoveraRace({super.key, required this.controller, this.visible = true});

  final MoveraRaceController controller;

  /// False while the card is not the shown one: the round pauses. It also
  /// pauses while its route is covered (a modal on top) or tickers are muted.
  final bool visible;

  @override
  State<MoveraRace> createState() => _MoveraRaceState();
}

class _MoveraRaceState extends State<MoveraRace>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _foreground = true;
  bool _onTop = true;
  double _dragDx = 0;
  bool _dragUsed = false;

  MoveraRaceController get _c => widget.controller;
  FilbyteEngine get _e => _c.engine;
  bool get _playing => _e.phase == DriveRoundPhase.playing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_onController);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onTop =
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didUpdateWidget(covariant MoveraRace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
    }
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_onController);
    _ticker.dispose();
    super.dispose();
  }

  void _onController() {
    _sync();
    if (mounted) setState(() {});
  }

  void _sync() {
    if (_playing && widget.visible && _foreground && _onTop && _c.open) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _e.step(dt);
  }

  void _dragStart(DragStartDetails _) {
    _dragDx = 0;
    _dragUsed = false;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _dragDx += d.delta.dx;
    if (!_dragUsed && _dragDx.abs() > 18) {
      _dragUsed = true;
      _e.steer(_dragDx > 0 ? 1 : -1);
    }
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (!_dragUsed && v.abs() > 200) _e.steer(v > 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final playing = _playing;
    // ModalRoute.of registers the dependency that re-runs
    // didChangeDependencies when the route stops / starts being on top.
    ModalRoute.of(context);
    // One detector over the WHOLE card (road, pills, hint bar, panel): while
    // a round plays every start point steers. Idle it claims nothing, so the
    // card stack under the game takes the swipe.
    return GestureDetector(
      key: const ValueKey('race-surface'),
      behavior: HitTestBehavior.translucent,
      // Wins taps over the hidden card's Spela underneath.
      onTap: () {},
      onHorizontalDragStart: playing ? _dragStart : null,
      onHorizontalDragUpdate: playing ? _dragUpdate : null,
      onHorizontalDragEnd: playing ? _dragEnd : null,
      child: RepaintBoundary(
        child: ColoredBox(
          color: const Color(0xFF0F2A22),
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: CustomPaint(painter: FilbytePainter(_e))),
              Positioned(
                left: 12,
                top: 10,
                child: _Pill(l10n.raceName, bg: const Color(0xCC0F2A22)),
              ),
              Positioned(
                right: 12,
                top: 10,
                // The only part rebuilt each frame, in its own layer.
                child: RepaintBoundary(
                  child: ListenableBuilder(
                    listenable: _e,
                    builder: (_, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _Pill('${_e.coins}', lead: const _MiniCoin()),
                        const SizedBox(height: 6),
                        _Pill('${_e.kmh} km/h'),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 26,
                  color: const Color(0x73000000),
                  alignment: Alignment.center,
                  child: Text(
                    l10n.driveGameFilbyteHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE8F5EC),
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              if (!playing) _overlay(context),
              if (!playing)
                Positioned(
                  right: 2,
                  bottom: 28,
                  child: IconButton(
                    key: const ValueKey('race-close'),
                    tooltip: l10n.raceClose,
                    onPressed: _c.close,
                    icon: const Icon(Icons.close, color: Colors.white70),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context) {
    final l10n = context.l10n;
    final over = _e.phase == DriveRoundPhase.over;
    return Center(
      child: Container(
        key: ValueKey(over ? 'race-over' : 'race-ready'),
        width: 250,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xE00F2A22),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              over
                  ? (_e.crashed ? l10n.driveGameCrash : l10n.driveGameWin)
                  : l10n.raceName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (over) ...[
              _Stars(_e.stars),
              Text(
                l10n.driveGameCoins('${_e.coins}'),
                style: const TextStyle(color: Color(0xFFF5C542), fontSize: 16),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              l10n.driveGameBest('${_c.best}'),
              style: TextStyle(
                color: over ? Colors.white70 : const Color(0xFFF5C542),
                fontSize: over ? 12 : 15,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              key: const ValueKey('race-start'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1AA34A),
              ),
              onPressed: _c.start,
              child: Text(over ? l10n.gamePlayAgain : l10n.driveGameStart),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars(this.n);
  final int n;

  @override
  Widget build(BuildContext context) => Row(
    key: ValueKey('race-stars-$n'),
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Icon(
          i < n ? Icons.star_rounded : Icons.star_outline_rounded,
          color: const Color(0xFFF5C542),
          size: 26,
        ),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.bg = const Color(0x8C000000), this.lead});
  final String text;
  final Color bg;
  final Widget? lead;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lead != null) ...[lead!, const SizedBox(width: 5)],
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _MiniCoin extends StatelessWidget {
  const _MiniCoin();

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0xFFF5C542),
      shape: BoxShape.circle,
    ),
    child: const Text(
      'M',
      style: TextStyle(
        color: Color(0xFFD99A18),
        fontSize: 9,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
