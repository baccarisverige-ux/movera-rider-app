import 'dart:math' as math;

/// The push of the ride list (owner 2026-12-23, job-11-push-both-ways.mp4).
///
/// While the sheet closes from full to its middle stop the chosen ride goes
/// up to the list's top; it closes the empty space to the row above it,
/// touches it and takes it along, that one the next, and so on. While the
/// sheet opens it is the other way round: the first row comes down, touches
/// the next, until they reach the chosen one and take it along.
///
/// Only sums, no widgets: each row has a LIFT, how far it is drawn over its
/// own place. Two walls close in on every lift, one per direction, and a row
/// moves only when a wall reaches it. So a finger that turns back never makes
/// a jump, and the space between two rows is never used up: no row can lie
/// over another one, at any position.
class PushChain {
  List<double> _lifts = const [];
  List<bool> _open = const [];
  final List<({double at, double way, int row})> _touches = [];
  double? _last;

  /// How far each row down to the chosen one is drawn over its own place;
  /// the rows under the chosen one go with it.
  List<double> get lifts => _lifts;

  /// How far row [i] is drawn over its own place: [lifts], and the rows over
  /// the chosen one a little more at the end, until they are wholly under
  /// the list's edge ([edge] is the empty strip there).
  double drawn(int i, {double edge = 0}) => _lifts.isEmpty
      ? 0
      : i < _lifts.length - 1
      ? _lifts[i] + edge * _tucked
      : _lifts.last;
  double _tucked = 0;

  /// How far the sheet is held back now (up while closing: positive).
  double get hold => _hold;
  double _hold = 0;

  /// How hard row [i] is touched now, 0 to 1.
  double pressOn(int i) => _press[i] ?? 0;
  final Map<int, double> _press = {};

  /// Every touch so far (each one a light tap for the finger).
  int touches = 0;

  /// The most the sheet is held back at a touch, and over how much of the
  /// sheet's way that comes; it is gone again after about five times that.
  /// [holdMost] * e / [holdOver] stays under 1: the sheet slows down under
  /// the finger, it never goes the other way.
  static const double holdMost = 4.5;
  static const double holdOver = 16;

  /// The rows are apart again by this much before a new touch counts, so a
  /// finger that shakes around one point gives one tap.
  static const double apart = 8;

  /// Over which part of the way the rows spread out again while opening.
  static const double spread = 0.42;

  void clear() {
    _lifts = const [];
    _open = const [];
    _touches.clear();
    _press.clear();
    _hold = 0;
    _tucked = 0;
    _last = null;
  }

  /// All rows at one lift, as at the middle stop and under it.
  void _together(int rows, double lift) {
    _lifts = List.filled(rows, lift);
    _open = List.filled(math.max(0, rows - 1), true);
    _touches.clear();
    _press.clear();
    _hold = 0;
  }

  /// A touch holds the sheet, unless one at nearly the same place does so
  /// already (rows packed together touch at once) or one of the other way is
  /// still at work (the finger turned back): held twice, the sheet would go
  /// against the finger.
  void _addTouch(double at, int row, {required bool closing}) {
    final way = closing ? 1.0 : -1.0;
    for (final t in _touches) {
      if (t.way == way) {
        if ((at - t.at).abs() < holdOver * 0.75) return;
      } else if ((at - t.at) * t.way > 0) {
        return;
      }
    }
    _touches.add((at: at, way: way, row: closing ? row : row + 1));
  }

  /// The chosen ride is row [gaps].length. [gaps] is the empty space under
  /// each row over it (0: that row is one part with the next, a heading).
  /// [home] and [top] are the chosen ride's lift with the sheet full and at
  /// its middle stop, [share] is how far the sheet is on that way (0 full, 1
  /// middle), [sheet] its place in points (growing while it closes).
  void move({
    required List<double> gaps,
    required double home,
    required double top,
    required double share,
    required double sheet,
  }) {
    final rows = gaps.length + 1;
    final way = home + (top - home) * share.clamp(0.0, 1.0);
    final last = _last;
    _last = sheet;
    if (top <= home + 0.5 || way >= top - 0.01) {
      _together(rows, way);
      _tucked = top <= home + 0.5 ? 0 : 1;
      return;
    }
    _tucked = (1 - (top - way) / 40).clamp(0.0, 1.0);
    final above = List<double>.filled(rows, 0);
    for (var i = 1; i < rows; i++) {
      above[i] = above[i - 1] + gaps[i - 1];
    }
    final all = above.last;
    final gone = ((way - home) / (spread * (top - home))).clamp(0.0, 1.0);
    final packed = gone * gone * (3 - 2 * gone);
    double low(int i) => math.max(home, way - (all - above[i]));
    double high(int i) => math.min(top, way + above[i] * packed);
    if (_lifts.length != rows) {
      _together(rows, 0);
      _lifts = [for (var i = 0; i < rows; i++) low(i)];
    }
    _lifts = [for (var i = 0; i < rows; i++) _lifts[i].clamp(low(i), high(i))];
    for (var i = 0; i < gaps.length; i++) {
      final gap = gaps[i];
      if (gap < 1) continue;
      final used = _lifts[i + 1] - _lifts[i];
      if (used >= gap - 0.25) {
        if (_open[i] && last != null && sheet != last) {
          touches++;
          _addTouch(sheet, i, closing: sheet > last);
        }
        _open[i] = false;
      } else if (used < gap - math.min(apart, gap / 2)) {
        _open[i] = true;
      }
    }
    _press.clear();
    var held = 0.0;
    _touches.removeWhere((t) => (sheet - t.at) * t.way > holdOver * 9);
    for (final t in _touches) {
      final since = (sheet - t.at) * t.way / holdOver;
      if (since <= 0) continue;
      final force = since * math.exp(1 - since);
      held += t.way * force;
      _press[t.row] = math.max(_press[t.row] ?? 0, force);
    }
    // Nothing is held at the stops.
    final part = (way - home) / (top - home);
    _hold = holdMost * held * (math.min(part, 1 - part) / 0.15).clamp(0.0, 1.0);
  }
}
