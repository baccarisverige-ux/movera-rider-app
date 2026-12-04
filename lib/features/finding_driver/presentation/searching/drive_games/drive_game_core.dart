import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// Owner 2026-12-03 (plan/screens-2026-12-03-games, game 1; named
/// "Movera Race" by the owner): the logic of the Movera Park driving game, free of widgets so tests can
/// drive it frame by frame. Coordinates are the mockup's 334 x 300 world.
const double kWorldW = 334;
const double kWorldH = 300;

enum DriveRoundPhase { ready, playing, over }

/// 1-3 stars for a Filbyte run by the coins taken.
int filbyteStars(int coins) => coins >= 12
    ? 3
    : coins >= 6
    ? 2
    : 1;

class FilbyteObstacle {
  FilbyteObstacle(this.lane, this.y, this.color);
  final int lane;
  double y;
  final int color;
}

class FilbyteCoin {
  FilbyteCoin(this.lane, this.y);
  final int lane;
  double y;
  bool taken = false;
  double takenAt = 0;
}

/// Movera Race (mockup game 1 "Filbyte"): 3 lanes, swipe to change lane, dodge cars, take M coins.
class FilbyteEngine extends ChangeNotifier {
  FilbyteEngine({math.Random? random}) : _rnd = random ?? math.Random();

  static const lanesX = <double>[
    kWorldW / 2 - 90,
    kWorldW / 2,
    kWorldW / 2 + 90,
  ];
  static const carY = kWorldH - 80;
  static const roundSeconds = 20.0;
  static const obstacleColors = <int>[
    0xFFE2574C,
    0xFF3D7EE0,
    0xFFF0A030,
    0xFF8A5AD6,
  ];

  final math.Random _rnd;
  DriveRoundPhase phase = DriveRoundPhase.ready;
  double t = 0;
  int lane = 1;

  /// The drawn lane position (eases toward [lane]).
  double laneVis = 1;
  double tilt = 0;
  int coins = 0;
  bool crashed = false;
  double roadOffset = 0;
  final obstacles = <FilbyteObstacle>[];
  final coinList = <FilbyteCoin>[];
  double _nextSpawn = 0.6;

  /// World units per second; slowly rises.
  double get speed => 230 + t * 6;
  int get kmh => (60 + t * 4).round();
  int get stars => filbyteStars(coins);

  void start() {
    phase = DriveRoundPhase.playing;
    t = 0;
    lane = 1;
    laneVis = 1;
    coins = 0;
    crashed = false;
    obstacles.clear();
    coinList.clear();
    _nextSpawn = 0.6;
    notifyListeners();
  }

  /// A swipe: -1 left, 1 right. Ignored unless playing.
  void steer(int dir) {
    if (phase != DriveRoundPhase.playing) return;
    lane = (lane + dir).clamp(0, 2);
    tilt = 0.25 * dir;
    notifyListeners();
  }

  void step(double dt) {
    if (phase != DriveRoundPhase.playing) return;
    t += dt;
    final dy = speed * dt;
    roadOffset = (roadOffset + dy) % 40;
    laneVis += (lane - laneVis) * math.min(1, dt * 14);
    tilt *= math.max(0, 1 - dt * 8);
    for (final o in obstacles) {
      o.y += dy;
    }
    for (final c in coinList) {
      if (!c.taken) c.y += dy;
    }
    obstacles.removeWhere((o) => o.y > kWorldH + 120);
    coinList.removeWhere(
      (c) =>
          (!c.taken && c.y > kWorldH + 100) ||
          (c.taken && t - c.takenAt > 0.35),
    );
    if (t >= _nextSpawn) _spawn();
    final carX = _x(laneVis);
    for (final o in obstacles) {
      if ((lanesX[o.lane] - carX).abs() < 26 && (o.y - carY).abs() < 46) {
        crashed = true;
        phase = DriveRoundPhase.over;
        notifyListeners();
        return;
      }
    }
    for (final c in coinList) {
      if (!c.taken &&
          (lanesX[c.lane] - carX).abs() < 26 &&
          (c.y - carY).abs() < 30) {
        c.taken = true;
        c.takenAt = t;
        coins++;
      }
    }
    if (t >= roundSeconds) phase = DriveRoundPhase.over;
    notifyListeners();
  }

  static double _x(double l) => l <= 1
      ? lanesX[0] + (lanesX[1] - lanesX[0]) * l
      : lanesX[1] + (lanesX[2] - lanesX[1]) * (l - 1);
  double get carX => _x(laneVis);

  void _spawn() {
    final blocked = _rnd.nextInt(3);
    obstacles.add(
      FilbyteObstacle(
        blocked,
        -120,
        obstacleColors[_rnd.nextInt(obstacleColors.length)],
      ),
    );
    final free = (blocked + 1 + _rnd.nextInt(2)) % 3;
    for (var i = 0; i < 2; i++) {
      coinList.add(FilbyteCoin(free, -120 - i * 28.0));
    }
    _nextSpawn = t + math.max(0.5, 0.9 - t * 0.02);
  }

  /// Tests: put a car or a coin right in front of the player's car.
  @visibleForTesting
  void placeObstacle(int lane, double y) =>
      obstacles.add(FilbyteObstacle(lane, y, obstacleColors[0]));
  @visibleForTesting
  void placeCoin(int lane, double y) => coinList.add(FilbyteCoin(lane, y));
  @visibleForTesting
  void holdSpawns() => _nextSpawn = double.infinity;
}

/// Best score per game, on this phone only (no server).
class DriveGameBest {
  static String key(String game) => 'movera_park.best.$game';

  static Future<int> read(String game) async {
    final p = await PreferencesStore.load();
    return p.getInt(key(game)) ?? 0;
  }

  /// Stores [score] when it beats the saved best; returns the best.
  static Future<int> offer(String game, int score) async {
    final p = await PreferencesStore.load();
    final old = p.getInt(key(game)) ?? 0;
    if (score > old) {
      await p.setInt(key(game), score);
      return score;
    }
    return old;
  }
}
