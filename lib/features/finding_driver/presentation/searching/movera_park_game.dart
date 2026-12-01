import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// Owner 2026-11-30 (contract v0.18.192 `contract.json#searchingSheet.game`):
/// Movera Park, a tap-to-stop parking game. The car glides toward the green
/// spot; a tap stops it; the score is by distance ("Perfekt!" on the spot).
/// A 3-2-1 start hint, the score top right. Local only and silent; it closes
/// by itself when a driver accepts ([active] false).
class MoveraParkGame extends StatefulWidget {
  const MoveraParkGame({
    super.key,
    required this.onClose,
    this.active = true,
    this.random,
  });

  final VoidCallback onClose;
  final bool active;
  final math.Random? random;

  static const carAsset = 'assets/images/searching/park_car.png';

  @override
  State<MoveraParkGame> createState() => MoveraParkGameState();
}

enum ParkPhase { countdown, driving, stopped }

class MoveraParkGameState extends State<MoveraParkGame>
    with TickerProviderStateMixin {
  late final math.Random _rnd = widget.random ?? math.Random();
  late final AnimationController _count = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );
  late AnimationController _drive = _newDrive();
  ParkPhase _phase = ParkPhase.countdown;
  int _score = 0;
  int _last = 0;

  /// Where the spot sits along the lane (0-1) this round.
  double _spot = 0.7;

  ParkPhase get phase => _phase;
  int get score => _score;
  int get lastPoints => _last;
  double get carPosition => _drive.value;
  double get spot => _spot;

  AnimationController _newDrive() => AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 1500 + _rnd.nextInt(700)),
  );

  @override
  void initState() {
    super.initState();
    _round();
  }

  void _round() {
    _spot = 0.55 + _rnd.nextDouble() * 0.3;
    _phase = ParkPhase.countdown;
    _count.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() => _phase = ParkPhase.driving);
      _drive.forward(from: 0).whenComplete(() {
        if (mounted && _phase == ParkPhase.driving) stop();
      });
    });
  }

  /// The tap: stops the car and scores the distance to the spot.
  void stop() {
    if (_phase != ParkPhase.driving) return;
    _drive.stop();
    final miss = (_drive.value - _spot).abs();
    _last = miss < 0.02
        ? 100
        : miss < 0.06
        ? 70
        : miss < 0.12
        ? 40
        : miss < 0.2
        ? 10
        : 0;
    setState(() {
      _score += _last;
      _phase = ParkPhase.stopped;
    });
  }

  void again() {
    _drive.dispose();
    _drive = _newDrive();
    setState(_round);
  }

  /// Screenshots only: the car frozen at [value] while driving.
  @visibleForTesting
  void freezeDriving(double value) {
    _count.stop();
    _count.value = 1;
    _drive.value = value;
    setState(() => _phase = ParkPhase.driving);
  }

  @override
  void didUpdateWidget(covariant MoveraParkGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onClose());
    }
  }

  @override
  void dispose() {
    _count.dispose();
    _drive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('movera-park-game'),
      decoration: BoxDecoration(
        color: const Color(0xFF0F2A22),
        borderRadius: BorderRadius.circular(26),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        key: const ValueKey('park-tap-area'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => stop(),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _drive,
                  builder: (context, _) =>
                      LayoutBuilder(builder: (context, c) => _scene(c.biggest)),
                ),
              ),
            ),
            Positioned(
              top: 14,
              left: 16,
              child: Text(
                'Movera Park',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 52,
              child: Container(
                key: const ValueKey('park-score'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  l10n.parkGameScore('$_score'),
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                key: const ValueKey('park-close'),
                tooltip: l10n.parkGameClose,
                onPressed: widget.onClose,
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ),
            if (_phase == ParkPhase.countdown)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _count,
                  builder: (context, _) => _overlay(
                    '${3 - (_count.value * 3).floor().clamp(0, 2)}',
                    l10n.parkGameHint,
                  ),
                ),
              ),
            if (_phase == ParkPhase.stopped)
              Positioned.fill(
                child: _overlay(
                  _last >= 100
                      ? l10n.parkGamePerfect
                      : _last >= 40
                      ? l10n.parkGameGood
                      : l10n.parkGameMiss,
                  '+$_last',
                  action: TextButton(
                    key: const ValueKey('park-again'),
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0F2A22),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                    ),
                    onPressed: again,
                    child: Text(l10n.parkGameAgain),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _overlay(String big, String small, {Widget? action}) => IgnorePointer(
    ignoring: action == null,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            big,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 40,
              fontWeight: FontWeight.w800,
              shadows: const [Shadow(color: Color(0x88000000), blurRadius: 12)],
            ),
          ),
          Text(
            small,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(color: Colors.white, fontSize: 14),
          ),
          if (action != null) ...[const SizedBox(height: 12), action],
        ],
      ),
    ),
  );

  Widget _scene(Size size) {
    final laneTop = size.height * 0.42;
    final laneH = size.height * 0.34;
    const carW = 120.0;
    final travel = size.width - carW - 24;
    final spotW = carW + 28;
    final spotX = 12 + travel * _spot - 14;
    final carX = 12 + travel * _drive.value;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: laneTop,
          height: laneH,
          child: const DecoratedBox(
            decoration: BoxDecoration(color: Color(0xFF39434A)),
          ),
        ),
        Positioned(
          left: spotX,
          top: laneTop + 6,
          width: spotW,
          height: laneH - 12,
          child: Container(
            key: const ValueKey('park-spot'),
            decoration: BoxDecoration(
              color: const Color(0x5522C55E),
              border: Border.all(color: const Color(0xFF22C55E), width: 3),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        Positioned(
          left: carX,
          top: laneTop + (laneH - 72) / 2,
          width: carW,
          height: 72,
          child: Image.asset(
            MoveraParkGame.carAsset,
            key: const ValueKey('park-car'),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ],
    );
  }
}

/// Opens the game as a sheet modal over the searching screen.
Future<void> showMoveraParkGame(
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
          builder: (_, on, _) => MoveraParkGame(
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
