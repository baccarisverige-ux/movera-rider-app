import 'dart:math' as math;

import 'package:flutter/material.dart';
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
  bool _open = false;
  int _best = 0;
  DriveRoundPhase _phase = DriveRoundPhase.ready;

  /// True while the card shows the game instead of its picture and text.
  bool get open => _open;
  int get best => _best;

  void openGame() {
    if (_open) return;
    _open = true;
    engine.phase = DriveRoundPhase.ready;
    _phase = DriveRoundPhase.ready;
    notifyListeners();
    DriveGameBest.read(bestKey).then((b) {
      _best = b;
      if (_open) notifyListeners();
    });
  }

  /// Back to the card (a driver accepted, or the close button).
  void close() {
    if (!_open) return;
    _open = false;
    engine.phase = DriveRoundPhase.ready;
    _phase = DriveRoundPhase.ready;
    MoveraRace.capturingHorizontal.value = false;
    notifyListeners();
  }

  void start() => engine.start();

  void _onEngine() {
    if (engine.phase == _phase) return;
    _phase = engine.phase;
    MoveraRace.capturingHorizontal.value =
        _open && _phase == DriveRoundPhase.playing;
    if (_phase == DriveRoundPhase.over) {
      DriveGameBest.offer(bestKey, engine.coins).then((b) {
        _best = b;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    engine.removeListener(_onEngine);
    engine.dispose();
    MoveraRace.capturingHorizontal.value = false;
    super.dispose();
  }
}

/// The searching card stack with Movera Race laid INSIDE its game card:
/// while the game is open it covers the front card exactly (same size and
/// corners), so the card's picture and text become the game. The stack file
/// is not changed (job claude/rider-card-swipe-smooth owns it).
///
/// Before the start and after game over a left/right swipe on the game
/// closes it and changes card like a swipe on any card (the stack's own
/// [SearchingCardStackState.go]); while a round plays the game steers.
class MoveraRaceInCard extends StatelessWidget {
  const MoveraRaceInCard({
    super.key,
    required this.race,
    required this.stackKey,
    required this.stack,
    this.cardHeight = 360,
    this.dotsWidth = 16,
    this.radius = 26,
  });

  final MoveraRaceController race;
  final GlobalKey<SearchingCardStackState> stackKey;

  /// The SearchingCardStack, built with [stackKey].
  final Widget stack;
  final double cardHeight;

  /// The dots column right of the cards (10 px gap + 6 px dots).
  final double dotsWidth;
  final double radius;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: race,
    builder: (context, _) {
      // The cards must not auto-advance under an open game.
      if (race.open) stackKey.currentState?.stopAuto();
      return Stack(
        children: [
          stack,
          if (race.open)
            Positioned(
              key: const ValueKey('race-in-card'),
              left: 0,
              top: 0,
              right: dotsWidth,
              height: cardHeight,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: MoveraRace(
                  controller: race,
                  onIdleSwipe: (dir) {
                    race.close();
                    stackKey.currentState?.go(dir);
                  },
                ),
              ),
            ),
        ],
      );
    },
  );
}

class MoveraRace extends StatefulWidget {
  const MoveraRace({
    super.key,
    required this.controller,
    this.visible = true,
    this.onIdleSwipe,
  });

  final MoveraRaceController controller;

  /// A left (1 = next card) or right (-1) swipe while no round plays.
  final ValueChanged<int>? onIdleSwipe;

  /// False while the card is not the shown one: the round pauses.
  final bool visible;

  /// True only while a round is playing: the card stack must not change
  /// card on a horizontal swipe (SearchingCardStack.swipeBlocked, #738).
  static final ValueNotifier<bool> capturingHorizontal = ValueNotifier<bool>(
    false,
  );

  @override
  State<MoveraRace> createState() => _MoveraRaceState();
}

class _MoveraRaceState extends State<MoveraRace>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _foreground = true;
  double _dragDx = 0;
  bool _dragUsed = false;

  MoveraRaceController get _c => widget.controller;
  FilbyteEngine get _e => _c.engine;
  bool get _playing => _e.phase == DriveRoundPhase.playing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(covariant MoveraRace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_sync);
      widget.controller.addListener(_sync);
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
    _c.removeListener(_sync);
    _ticker.dispose();
    super.dispose();
  }

  void _sync() {
    if (_playing && widget.visible && _foreground && _c.open) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _e.step(dt);
  }

  /// Whether the drag began during a round: such a drag only steers, even
  /// when the round ends (or the build lags a frame) before it lifts.
  bool _dragSteers = false;

  void _dragStart(DragStartDetails _) {
    _dragDx = 0;
    _dragUsed = false;
    _dragSteers = _playing;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _dragDx += d.delta.dx;
    if (!_dragSteers && _playing) _dragSteers = true;
    if (_dragSteers && !_dragUsed && _dragDx.abs() > 18) {
      _dragUsed = true;
      _e.steer(_dragDx > 0 ? 1 : -1);
    }
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_dragSteers || _playing) {
      if (!_dragUsed && v.abs() > 200) _e.steer(v > 0 ? 1 : -1);
      return;
    }
    if (_dragDx.abs() > 40 || v.abs() > 300) {
      widget.onIdleSwipe?.call((_dragDx + v / 10) < 0 ? 1 : -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final playing = _playing;
    final claims = playing || widget.onIdleSwipe != null;
    return ColoredBox(
      color: const Color(0xFF0F2A22),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: GestureDetector(
              key: const ValueKey('race-surface'),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: claims ? _dragStart : null,
              onHorizontalDragUpdate: claims ? _dragUpdate : null,
              onHorizontalDragEnd: claims ? _dragEnd : null,
              child: CustomPaint(painter: FilbytePainter(_e)),
            ),
          ),
          Positioned(
            left: 12,
            top: 10,
            child: _Pill(l10n.raceName, bg: const Color(0xCC0F2A22)),
          ),
          Positioned(
            right: 12,
            top: 10,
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
                style: const TextStyle(color: Color(0xFFE8F5EC), fontSize: 12),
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
