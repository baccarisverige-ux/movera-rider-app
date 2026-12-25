import 'dart:math' as math;

/// The push of the ride list (owner 2026-12-23: "when try to close the below
/// category stuck with the down sheet, so in that moment it push. And feel
/// the push"; owner 2026-12-25: "never change size of others !! And make
/// vibration feeling like the selected cathegorie push the other under
/// sheet").
///
/// The list is ONE piece at every height of the sheet: no card gives way, no
/// space closes. It goes down with the sheet until the chosen ride's frame
/// stands on the payment line; there it stays, and the sheet's top comes down
/// over the cards above it. Opening is the same way back.
///
/// Only sums, no widgets. [lift] is how far the whole list is drawn over its
/// own place under the sheet's top. It depends on where the sheet is and on
/// nothing else, so a finger that turns back never makes a jump.
class PushChain {
  /// How far the list is drawn over its own place.
  double get lift => _lift;
  double _lift = 0;
  double _base = 0;

  /// How far the sheet is held back under the finger now, and how hard the
  /// chosen card is felt, 0 to 1.
  double get hold => _hold;
  double _hold = 0;
  double get force => _force;
  double _force = 0;

  final List<({double at, double most})> _touches = [];
  double? _last;
  bool _closing = false;

  /// How many times the frame came onto the line to push so far.
  int landings = 0;

  /// Is there room between the frame and the line since the last touch?
  bool? _apart;

  /// Card by card: is it under the sheet's top?
  final Map<int, bool> _under = {};

  /// The most the sheet is held back when the frame reaches the line, and
  /// when a card goes under; over how much of the sheet's way that comes.
  /// It is gone again after about five times that. [holdLine] * e /
  /// [holdOver] stays under 1: the sheet slows down under the finger, it
  /// never goes against it.
  static const double holdLine = 4.5;
  static const double holdCard = 2;
  static const double holdOver = 16;

  /// Room of this much is needed before the frame touches the line again.
  static const double again = 8;

  /// A card is under when its middle is this far over the edge, and back when
  /// it is this far below: a finger that shakes there gives one tick.
  static const double shake = 6;

  /// The list is where the rider left it: nothing is stuck or held.
  void clear() {
    _lift = 0;
    _base = 0;
    _hold = 0;
    _force = 0;
    _touches.clear();
    _last = null;
    _closing = false;
    _apart = null;
  }

  /// Other rows: nothing is known of them.
  void forget() => _under.clear();

  /// [base]: the list's lift with nothing stuck (as the rider left it).
  /// [stuck]: the lift at which the chosen frame stands on the line (less than
  /// [base]: it is still over the line). [sheet]: the sheet's way down.
  /// [pushes]: there are cards over the chosen one.
  void move({
    required double base,
    required double stuck,
    required double sheet,
    bool pushes = true,
  }) {
    final last = _last;
    _last = sheet;
    _closing = last != null && sheet > last;
    _base = base;
    _lift = math.max(base, stuck);
    final left = base - stuck;
    if (left > again || (left > 0.5 && _apart == null)) {
      _apart = true;
    } else if (left <= 0.5 && _closing && (_apart ?? true)) {
      _apart = false;
      if (pushes) {
        landings++;
        _touch(sheet, holdLine);
      }
    }
    _feel(sheet);
  }

  /// How many cards went under the sheet's top, or came back, since the last
  /// look. [middles]: each card's middle under the edge (less than 0: over
  /// it), by its place in the list.
  int crossed(Map<int, double> middles) {
    var count = 0;
    for (final MapEntry(key: card, value: middle) in middles.entries) {
      final was = _under[card];
      final now = was == null
          ? middle < 0
          : was
          ? middle <= shake
          : middle < -shake;
      if (was != null && was != now) count++;
      _under[card] = now;
    }
    final sheet = _last;
    if (count > 0 && _closing && sheet != null) _touch(sheet, holdCard);
    return count;
  }

  /// The list's lift under the sheet as it is DRAWN, a little higher than the
  /// finger has it ([hold]): the frame stands on the line all the same.
  void drawnStuckAt(double stuck) => _lift = math.max(_base, stuck);

  void _touch(double sheet, double most) {
    // Held twice at nearly one place, the sheet would stand still.
    if (_touches.any((t) => (sheet - t.at).abs() < holdOver * 0.75)) return;
    _touches.add((at: sheet, most: most));
  }

  void _feel(double sheet) {
    _hold = 0;
    _force = 0;
    _touches.removeWhere((t) => (sheet - t.at).abs() > holdOver * 9);
    for (final t in _touches) {
      final since = (sheet - t.at) / holdOver;
      if (since <= 0) continue;
      final force = since * math.exp(1 - since);
      _hold += t.most * force;
      _force = math.max(_force, force);
    }
  }
}
