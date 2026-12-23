import 'dart:math' as math;

/// Plan job 18 (owner 2026-12-22: the Google logo "must move with the sheet
/// like smoothly, like it's one part"): one rule from the sheet's position
/// to the map's, for every screen with a sheet over its map.
///
/// The Maps SDK draws its logo in the bottom-left corner of the PADDED map.
/// The bottom padding puts it on the sheet's edge, and the top padding takes
/// the same change, so the map's centre stays. With equal padding the logo
/// can never pass that centre: near the full stop the map itself goes up at
/// the sheet's own speed, and the padding stands still.
abstract final class SheetMapRule {
  /// The least height the padded map keeps (never an empty map).
  static const double minRoom = 48;

  /// Over how much of the sheet's way the map changes from its own share to
  /// the sheet's speed, so it does not jerk.
  static const double easeOver = 80;

  /// How far the map goes up when the sheet stands [rise] above the stop it
  /// is measured from (below it: negative). [room] is the padded map's
  /// height at that stop, [share] the map's part of the sheet's way (0: the
  /// map stands still).
  static double lift(double rise, {required double room, double share = 0}) {
    if (rise <= 0) return rise * share;
    final spare = math.max(0.0, room - minRoom);
    // The padded map loses 2 * (1 - speed) per point of the sheet's way.
    final ease = math.min(easeOver, spare / (1 - share));
    final from = (spare - (1 - share) * ease) / (2 * (1 - share));
    if (rise <= from) return rise * share;
    final into = math.min(rise - from, ease);
    final eased = ease <= 0
        ? 0.0
        : into * share + (1 - share) * into * into / (2 * ease);
    return from * share + eased + math.max(0.0, rise - from - ease);
  }
}
