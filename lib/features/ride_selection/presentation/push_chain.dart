import 'dart:math' as math;

/// The push of the ride list (owner 2026-12-23: "when try to close the below
/// category stuck with the down sheet, so in that moment it push. And feel
/// the push").
///
/// The list goes down with the sheet as one piece. When the chosen ride's
/// frame reaches the payment line it is stuck there; the sheet's top keeps
/// coming down, and the rows over it come down onto it one after the other:
/// the space closes, they touch, they stand on it. Opening is the same way
/// back.
///
/// Only sums, no widgets. Each row has a LIFT, how far it is drawn over its
/// own place under the sheet's top. The lifts depend on where the sheet is
/// and on nothing else, so a finger that turns back never makes a jump; and
/// the space between two rows is never used up, so no row lies over another.
class PushChain {
  List<double> _lifts = const [];

  /// How far each row is drawn over its own place.
  List<double> get lifts => _lifts;

  /// How far the sheet is held back under the finger now.
  double get hold => _hold;
  double _hold = 0;

  /// How hard row [i] is touched now, 0 to 1.
  double pressOn(int i) => _press[i] ?? 0;
  final Map<int, double> _press = {};

  /// Every touch so far: the frame on the line, then each row on the next.
  int touches = 0;

  /// Contact by contact (0: the frame and the line, 1 and up: the row that
  /// many places over the chosen one): is there room again since the last
  /// touch?
  final Map<int, bool> _apart = {};
  final List<({double at, double most, int row})> _touches = [];
  double? _last;

  /// The most the sheet is held back when the frame reaches the line, and
  /// when a row over it touches; over how much of the sheet's way that comes.
  /// It is gone again after about five times that. [holdLine] * e /
  /// [holdOver] stays under 1: the sheet slows down under the finger, it
  /// never goes against it.
  static const double holdLine = 4.5;
  static const double holdRow = 2;
  static const double holdOver = 16;

  /// Room of this much is needed before the same touch counts again, so a
  /// finger that shakes around one point gives one tap.
  static const double again = 8;

  void clear() {
    _lifts = const [];
    _touches.clear();
    _press.clear();
    _apart.clear();
    _hold = 0;
    _last = null;
    _again = null;
  }

  /// [base]: every row's lift with nothing stuck (the list as the rider left
  /// it). [stuck]: the lift at which the chosen row's frame stands on the
  /// line (less than its base: it is still over the line). [gaps]: the empty
  /// space under each row over the chosen one (0: that row is one part with
  /// the next, a heading). [sheet]: the sheet's way down in points. [tuck]:
  /// how far (0 to 1) the rows over the chosen one are on their way under the
  /// sheet's top, at the very end; [edge]: the empty strip there.
  void move({
    required List<double> base,
    required int chosen,
    required List<double> gaps,
    required double stuck,
    required double sheet,
    double tuck = 0,
    double edge = 0,
  }) {
    final last = _last;
    _last = sheet;
    _again = (held) => _place(base, chosen, gaps, stuck - held, tuck, edge);
    final lifts = [...base];
    lifts[chosen] = math.max(base[chosen], stuck);
    final closing = last != null && sheet > last;
    _contact(0, base[chosen] - stuck, chosen, sheet, holdLine, closing);
    var room = 0.0;
    var contact = 0;
    for (var i = chosen - 1; i >= 0; i--) {
      room += gaps[i];
      lifts[i] = math.max(base[i], lifts[chosen] - room);
      if (gaps[i] < 1) continue;
      contact++;
      final left = gaps[i] - (lifts[i + 1] - lifts[i]);
      _contact(contact, left, i, sheet, holdRow, closing);
    }
    _place(base, chosen, gaps, stuck, tuck, edge);
    _press.clear();
    var held = 0.0;
    _touches.removeWhere((t) => (sheet - t.at).abs() > holdOver * 9);
    for (final t in _touches) {
      final since = (sheet - t.at) / holdOver;
      if (since <= 0) continue;
      final force = since * math.exp(1 - since);
      held += t.most * force;
      _press[t.row] = math.max(_press[t.row] ?? 0, force);
    }
    _hold = held;
  }

  /// The rows' lifts under a sheet that is DRAWN [held] points higher than the
  /// finger has it: the frame stands on the line all the same.
  void drawnHeldBack(double held) => _again?.call(held);
  void Function(double held)? _again;

  void _place(
    List<double> base,
    int chosen,
    List<double> gaps,
    double stuck,
    double tuck,
    double edge,
  ) {
    final lifts = [...base];
    lifts[chosen] = math.max(base[chosen], stuck);
    var room = 0.0;
    for (var i = chosen - 1; i >= 0; i--) {
      room += gaps[i];
      lifts[i] = math.max(base[i], lifts[chosen] - room);
    }
    for (var i = 0; i < chosen; i++) {
      lifts[i] += (lifts[chosen] + edge - lifts[i]) * tuck;
    }
    _lifts = lifts;
  }

  void _contact(
    int contact,
    double left,
    int row,
    double sheet,
    double most,
    bool closing,
  ) {
    if (left > again || (left > 0.5 && _apart[contact] == null)) {
      _apart[contact] = true;
    } else if (left <= 0.5 && closing && (_apart[contact] ?? true)) {
      _apart[contact] = false;
      touches++;
      // Held twice at nearly one place, the sheet would stand still.
      if (_touches.any((t) => (sheet - t.at).abs() < holdOver * 0.75)) return;
      _touches.add((at: sheet, most: most, row: row));
    }
  }
}
