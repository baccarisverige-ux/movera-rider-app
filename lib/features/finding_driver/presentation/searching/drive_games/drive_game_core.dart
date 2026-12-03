import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-03 (plan/screens-2026-12-03-games, games 1 and 2): the
/// logic of the two Movera Park driving games, free of widgets so tests can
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

/// 1-3 stars for a won pickup race by the seconds left (0 on a lost race).
int pickupStars(double secondsLeft, {bool won = true}) {
  if (!won) return 0;
  if (secondsLeft >= 4.5) return 3;
  if (secondsLeft >= 2) return 2;
  return 1;
}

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

/// Game 1 "Filbyte": 3 lanes, swipe to change lane, dodge cars, take M coins.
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

/// Game 2 "Hämta resenären": the car follows the blue route through a small
/// town; at each crossing the rider swipes the turn (left/right). Without
/// the right swipe the car waits at the crossing. Reach the pin in 12 s.
class PickupEngine extends ChangeNotifier {
  static const route = <Offset2>[
    Offset2(45, 250),
    Offset2(167, 250),
    Offset2(167, 150),
    Offset2(290, 150),
    Offset2(290, 88),
  ];
  static const limitSeconds = 12.0;
  static const speed = 65.0;

  /// How close to a crossing a swipe counts for it.
  static const armDistance = 70.0;

  DriveRoundPhase phase = DriveRoundPhase.ready;
  double t = 0;
  double s = 0;
  int armed = -1;
  bool won = false;
  int wrongSwipes = 0;

  static final List<double> _seg = [
    for (var i = 1; i < route.length; i++) route[i].distanceTo(route[i - 1]),
  ];
  static double get total => _seg.fold(0, (a, b) => a + b);

  double get secondsLeft => math.max(0, limitSeconds - t);
  int get stars => pickupStars(secondsLeft, won: won);

  /// Index of the next crossing (corner between segment i and i+1), or -1.
  int get _segIndex {
    var acc = 0.0;
    for (var i = 0; i < _seg.length; i++) {
      acc += _seg[i];
      if (s <= acc + 1e-6) return i;
    }
    return _seg.length - 1;
  }

  double _cornerAt(int i) {
    var acc = 0.0;
    for (var j = 0; j <= i; j++) {
      acc += _seg[j];
    }
    return acc;
  }

  /// -1 left, 1 right: the turn needed at the end of segment [i].
  static int turnAt(int i) {
    final a = route[i], b = route[i + 1], c = route[i + 2];
    final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    return cross > 0 ? 1 : -1;
  }

  void start() {
    phase = DriveRoundPhase.playing;
    t = 0;
    s = 0;
    armed = -1;
    won = false;
    wrongSwipes = 0;
    notifyListeners();
  }

  void steer(int dir) {
    if (phase != DriveRoundPhase.playing) return;
    final i = _segIndex;
    if (i >= _seg.length - 1) return;
    if (_cornerAt(i) - s > armDistance) return;
    if (turnAt(i) == dir) {
      armed = i;
    } else {
      wrongSwipes++;
      t += 0.5;
    }
    notifyListeners();
  }

  void step(double dt) {
    if (phase != DriveRoundPhase.playing) return;
    t += dt;
    final i = _segIndex;
    var next = s + speed * dt;
    if (i < _seg.length - 1 && armed < i) {
      next = math.min(next, _cornerAt(i));
    }
    s = math.min(total, next);
    if (s >= total - 1e-6) {
      won = true;
      phase = DriveRoundPhase.over;
    } else if (t >= limitSeconds) {
      t = limitSeconds;
      phase = DriveRoundPhase.over;
    }
    notifyListeners();
  }

  /// Car position and heading (radians, 0 = up) along the route.
  (double, double, double) get pose {
    var rest = s;
    for (var i = 0; i < _seg.length; i++) {
      if (rest <= _seg[i] || i == _seg.length - 1) {
        final k = math.min(1.0, rest / _seg[i]);
        final a = route[i], b = route[i + 1];
        var ang = math.atan2(b.y - a.y, b.x - a.x) + math.pi / 2;
        if (i > 0 && rest < 14) {
          final p = route[i - 1];
          final pa = math.atan2(a.y - p.y, a.x - p.x) + math.pi / 2;
          var d = ang - pa;
          while (d > math.pi) {
            d -= 2 * math.pi;
          }
          while (d < -math.pi) {
            d += 2 * math.pi;
          }
          final e = rest / 14;
          ang = pa + d * e * e * (3 - 2 * e);
        }
        return (a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, ang);
      }
      rest -= _seg[i];
    }
    return (route.last.x, route.last.y, 0);
  }

  /// True when the car waits at a crossing for the swipe.
  bool get waitingForTurn {
    final i = _segIndex;
    return phase == DriveRoundPhase.playing &&
        i < _seg.length - 1 &&
        armed < i &&
        _cornerAt(i) - s <= armDistance;
  }

  int get nextTurn {
    final i = _segIndex;
    return i < _seg.length - 1 ? turnAt(i) : 0;
  }
}

class Offset2 {
  const Offset2(this.x, this.y);
  final double x;
  final double y;
  double distanceTo(Offset2 o) =>
      math.sqrt(math.pow(x - o.x, 2) + math.pow(y - o.y, 2));
}

/// Best score per game, on this phone only (no server).
class DriveGameBest {
  static String key(String game) => 'movera_park.best.$game';

  static Future<int> read(String game) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(key(game)) ?? 0;
  }

  /// Stores [score] when it beats the saved best; returns the best.
  static Future<int> offer(String game, int score) async {
    final p = await SharedPreferences.getInstance();
    final old = p.getInt(key(game)) ?? 0;
    if (score > old) {
      await p.setInt(key(game), score);
      return score;
    }
    return old;
  }
}
