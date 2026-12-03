import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_core.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/drive_game_painters.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// Owner 2026-12-03 (plan/screens-2026-12-03-games): Movera Park's new
/// driving games. A start screen with two buttons, game 1 "Filbyte" (lane
/// switch) and game 2 "Hämta resenären" (race to the pickup). Silent; the
/// best score stays on this phone. It replaces the tap-to-stop
/// MoveraParkGame on the card (that file is kept, Rule 21).
///
/// Gestures: while a round plays the game owns horizontal drags (steering)
/// and [capturingHorizontal] is true; before the start and after game over
/// the game claims no drag, so a card stack can take left/right swipes.
/// Vertical drags are never claimed (the sheet moves).
class MoveraDriveGames extends StatefulWidget {
  const MoveraDriveGames({
    super.key,
    required this.onClose,
    this.active = true,
    this.visible = true,
    this.random,
  });

  final VoidCallback onClose;

  /// False once a driver accepts: the round pauses and the games close.
  final bool active;

  /// False while the card is not on screen: the round pauses.
  final bool visible;
  final math.Random? random;

  /// True only while a round is playing. The card stack listens to this to
  /// not change card on a horizontal swipe (hook-up: one line in the stack).
  static final ValueNotifier<bool> capturingHorizontal = ValueNotifier<bool>(
    false,
  );

  @override
  State<MoveraDriveGames> createState() => MoveraDriveGamesState();
}

enum DriveGame { filbyte, pickup }

class MoveraDriveGamesState extends State<MoveraDriveGames>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  DriveGame? _game;
  FilbyteEngine? _filbyte;
  PickupEngine? _pickup;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _foreground = true;
  double _dragDx = 0;
  bool _dragUsed = false;
  int _best = 0;
  int _lastPhaseIndex = -1;

  DriveGame? get game => _game;
  FilbyteEngine? get filbyte => _filbyte;
  PickupEngine? get pickup => _pickup;
  bool get paused => !_ticker.isActive && phase == DriveRoundPhase.playing;
  int get best => _best;

  /// Filbyte: coins; pickup: seconds left (stored in tenths).
  String get _bestText => _game == DriveGame.pickup
      ? '${(_best / 10).toStringAsFixed(1)} s'
      : '$_best';

  DriveRoundPhase get phase =>
      _filbyte?.phase ?? _pickup?.phase ?? DriveRoundPhase.ready;
  Listenable? get _engine => _filbyte ?? _pickup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant MoveraDriveGames oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    if (oldWidget.active && !widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onClose();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _filbyte?.dispose();
    _pickup?.dispose();
    MoveraDriveGames.capturingHorizontal.value = false;
    super.dispose();
  }

  bool get _mayRun => widget.active && widget.visible && _foreground;

  void _sync() {
    final playing = phase == DriveRoundPhase.playing;
    if (playing && _mayRun) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
    MoveraDriveGames.capturingHorizontal.value = playing;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _filbyte?.step(dt);
    _pickup?.step(dt);
  }

  void _onEngine() {
    final i = phase.index;
    if (i == _lastPhaseIndex) return;
    _lastPhaseIndex = i;
    if (phase == DriveRoundPhase.over) _saveBest();
    _sync();
    if (mounted) setState(() {});
  }

  Future<void> _saveBest() async {
    final g = _game;
    if (g == null) return;
    final score = g == DriveGame.filbyte
        ? _filbyte!.coins
        : (_pickup!.won ? (_pickup!.secondsLeft * 10).round() : 0);
    final b = await DriveGameBest.offer(g.name, score);
    if (mounted) setState(() => _best = b);
  }

  /// The start screen's buttons.
  Future<void> choose(DriveGame g) async {
    _filbyte?.dispose();
    _pickup?.dispose();
    _filbyte = null;
    _pickup = null;
    if (g == DriveGame.filbyte) {
      _filbyte = FilbyteEngine(random: widget.random)..addListener(_onEngine);
    } else {
      _pickup = PickupEngine()..addListener(_onEngine);
    }
    _lastPhaseIndex = DriveRoundPhase.ready.index;
    setState(() => _game = g);
    _sync();
    final b = await DriveGameBest.read(g.name);
    if (mounted) setState(() => _best = b);
  }

  void backToChoice() {
    _filbyte?.dispose();
    _pickup?.dispose();
    _filbyte = null;
    _pickup = null;
    setState(() => _game = null);
    _sync();
  }

  void startRound() {
    _filbyte?.start();
    _pickup?.start();
  }

  /// One swipe: -1 left, 1 right.
  void steer(int dir) {
    _filbyte?.steer(dir);
    _pickup?.steer(dir);
  }

  void _dragStart(DragStartDetails _) {
    _dragDx = 0;
    _dragUsed = false;
  }

  void _dragUpdate(DragUpdateDetails d) {
    _dragDx += d.delta.dx;
    if (!_dragUsed && _dragDx.abs() > 18) {
      _dragUsed = true;
      steer(_dragDx > 0 ? 1 : -1);
    }
  }

  void _dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (!_dragUsed && v.abs() > 200) steer(v > 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final playing = phase == DriveRoundPhase.playing;
    Widget body;
    if (_game == null) {
      body = _Chooser(onPick: choose);
    } else {
      final isFil = _game == DriveGame.filbyte;
      body = Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: GestureDetector(
              key: const ValueKey('drive-game-surface'),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: playing ? _dragStart : null,
              onHorizontalDragUpdate: playing ? _dragUpdate : null,
              onHorizontalDragEnd: playing ? _dragEnd : null,
              child: CustomPaint(
                painter: isFil
                    ? FilbytePainter(_filbyte!)
                    : PickupPainter(_pickup!),
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: 10,
            child: _Pill(
              '${isFil ? 1 : 2} · ${isFil ? l10n.driveGameFilbyte : l10n.driveGamePickup}',
              bg: const Color(0xCC0F2A22),
            ),
          ),
          Positioned(
            right: 12,
            top: 10,
            child: ListenableBuilder(
              listenable: _engine!,
              builder: (_, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _Pill(
                    isFil
                        ? '${_filbyte!.coins}'
                        : '${_pickup!.secondsLeft.toStringAsFixed(1)} s',
                    lead: isFil
                        ? const _MiniCoin()
                        : const Icon(
                            Icons.timer,
                            size: 15,
                            color: Colors.white,
                          ),
                  ),
                  if (isFil) ...[
                    const SizedBox(height: 6),
                    _Pill('${_filbyte!.kmh} km/h'),
                  ],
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
                isFil ? l10n.driveGameFilbyteHint : l10n.driveGamePickupHint,
                style: const TextStyle(color: Color(0xFFE8F5EC), fontSize: 12),
              ),
            ),
          ),
          if (!playing) _overlay(context, isFil),
        ],
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: const Color(0xFF0F2A22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            body,
            if (!playing)
              Positioned(
                right: 4,
                bottom: 30,
                child: IconButton(
                  tooltip: l10n.parkGameClose,
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context, bool isFil) {
    final l10n = context.l10n;
    final over = phase == DriveRoundPhase.over;
    String title;
    String sub;
    int? stars;
    if (!over) {
      title = isFil ? l10n.driveGameFilbyte : l10n.driveGamePickup;
      sub = l10n.driveGameBest(_bestText);
    } else if (isFil) {
      final e = _filbyte!;
      title = e.crashed ? l10n.driveGameCrash : l10n.driveGameWin;
      sub = l10n.driveGameCoins('${e.coins}');
      stars = e.stars;
    } else {
      final e = _pickup!;
      title = e.won ? l10n.driveGamePickupWin : l10n.driveGameTimeUp;
      sub = e.won
          ? l10n.driveGameSecondsLeft(e.secondsLeft.toStringAsFixed(1))
          : '';
      stars = e.stars;
    }
    return Center(
      child: Container(
        key: ValueKey(over ? 'drive-game-over' : 'drive-game-ready'),
        width: 290,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xE00F2A22),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (stars != null) _Stars(stars),
            const SizedBox(height: 4),
            if (sub.isNotEmpty)
              Text(
                sub,
                style: const TextStyle(color: Color(0xFFF5C542), fontSize: 16),
              ),
            if (over) ...[
              const SizedBox(height: 2),
              Text(
                l10n.driveGameBest(_bestText),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: backToChoice,
                  child: Text(
                    l10n.driveGameChooseAgain,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                FilledButton(
                  key: const ValueKey('drive-game-start'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1AA34A),
                  ),
                  onPressed: startRound,
                  child: Text(over ? l10n.gamePlayAgain : l10n.driveGameStart),
                ),
              ],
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
    key: ValueKey('drive-game-stars-$n'),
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

class _Chooser extends StatelessWidget {
  const _Chooser({required this.onPick});
  final ValueChanged<DriveGame> onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(DriveGame g, String label, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        width: 240,
        height: 52,
        child: FilledButton.icon(
          key: ValueKey('drive-game-pick-${g.name}'),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0F2A22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: () => onPick(g),
          icon: Icon(icon),
          label: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          l10n.driveGameChoose,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        button(DriveGame.filbyte, l10n.driveGameFilbyte, Icons.swap_horiz),
        button(DriveGame.pickup, l10n.driveGamePickup, Icons.place),
      ],
    );
  }
}

/// Opens the games in a sheet from the Movera Park card (as the old game).
Future<void> showMoveraDriveGames(
  BuildContext context, {
  required ValueNotifier<bool> active,
}) => MoveraSheet.show<void>(
  context: context,
  backgroundColor: Colors.transparent,
  builder: (sheetContext) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: SizedBox(
        height: 420,
        child: ValueListenableBuilder<bool>(
          valueListenable: active,
          builder: (_, on, _) => MoveraDriveGames(
            active: on,
            onClose: () {
              if (Navigator.of(sheetContext).canPop()) {
                Navigator.of(sheetContext).pop();
              }
            },
          ),
        ),
      ),
    ),
  ),
);

@visibleForTesting
void resetDriveGamesCapture() =>
    MoveraDriveGames.capturingHorizontal.value = false;
