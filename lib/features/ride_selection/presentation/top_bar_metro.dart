import 'package:flutter/widgets.dart';
import 'package:movera_rider/shared/widgets/slot_motion.dart';

/// CHOOSE-RIDE-REDESIGN point 1 (top-bar-metro-animation-v3.mp4): the top
/// bar shows the pickup, slides up to the drop-off, then back, in a loop:
/// [hold] on each face, [slide] between them, like a metro sign.
///
/// Reduce motion: no slide, the faces cross-fade. In widget tests
/// ([SlotMotion.enabled] false) and with a single face it stands still on
/// the first face. Both faces are laid out, so the bar's height (which the
/// camera fit measures) never changes while it moves.
class TopBarMetro extends StatefulWidget {
  const TopBarMetro({super.key, required this.faces});

  /// Pickup first, then drop-off.
  final List<Widget> faces;

  /// Owner (after TestFlight 92: "slow and soft"): each face stays 6 s;
  /// the change takes 900 ms (easeInOutCubic): the old line rises 8 pt and
  /// fades out over the first 60 %, the new one rises from 8 pt below and
  /// fades in over the last 60 % (they overlap in the middle). Reduce
  /// motion: a 300 ms cross-fade. The bar's size never changes.
  static const Duration hold = Duration(milliseconds: 6000);
  static const Duration slide = Duration(milliseconds: 900);
  static const Duration fade = Duration(milliseconds: 300);
  static const Duration cycleHalf = Duration(milliseconds: 6900);

  /// How far each line moves.
  static const double travel = 8;

  @override
  State<TopBarMetro> createState() => _TopBarMetroState();
}

class _TopBarMetroState extends State<TopBarMetro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: TopBarMetro.cycleHalf * 2,
  );

  bool _moving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClock();
  }

  @override
  void didUpdateWidget(TopBarMetro oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClock();
  }

  void _syncClock() {
    final move = SlotMotion.enabled && widget.faces.length > 1;
    if (move == _moving) return;
    _moving = move;
    if (move) {
      _clock.repeat();
    } else {
      _clock
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// How far the second face has come in (0 = first face shown, 1 = second)
  /// at [t] (0..1 of a full cycle).
  static double progressAt(double t, {bool reduced = false}) {
    const half = 6900.0;
    final ms = t * half * 2;
    const hold = 6000.0;
    final change = reduced ? 300.0 : 900.0;
    if (ms < hold) return 0;
    if (ms < hold + change) return (ms - hold) / change;
    if (ms < half + hold) return 1;
    if (ms < half + hold + change) return 1 + (ms - half - hold) / change;
    return 2;
  }

  /// Kept (Rule 21): the 1.6 s / 350 ms timing before the owner's change.
  // ignore: unused_element
  static double _oldProgressAt(double t) {
    const total = 1950.0 * 2;
    final ms = t * total;
    const hold = 1600.0, slide = 350.0;
    if (ms < hold) return 0;
    if (ms < hold + slide) {
      return Curves.easeInOut.transform((ms - hold) / slide);
    }
    if (ms < 2 * hold + slide) return 1;
    // The second face slides up and away; the first comes back from below.
    return 1 + Curves.easeInOut.transform((ms - 2 * hold - slide) / slide);
  }

  @override
  Widget build(BuildContext context) {
    final faces = widget.faces;
    if (faces.length < 2) {
      return faces.isEmpty ? const SizedBox.shrink() : faces.first;
    }
    final fade = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    // Owner: the switching pauses while a finger is on the bar.
    return Listener(
      onPointerDown: (_) => _hold(true),
      onPointerUp: (_) => _hold(false),
      onPointerCancel: (_) => _hold(false),
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _clock,
          builder: (context, _) {
            final p = progressAt(_clock.value, reduced: fade);
            return Stack(
              children: [
                _face(0, p, fade, faces[0]),
                _face(1, p, fade, faces[1]),
              ],
            );
          },
        ),
      ),
    );
  }

  void _hold(bool down) {
    if (!_moving) return;
    if (down) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  /// Face [index] at progress [p] (0..2; linear in time): 0..1 the first
  /// face goes and the second comes, 1..2 the other way round.
  Widget _face(int index, double p, bool fade, Widget child) {
    final firstChange = p <= 1;
    final t = firstChange ? p : p - 1;
    final outgoing = firstChange ? index == 0 : index == 1;
    final double opacity;
    final double dy;
    if (fade) {
      opacity = outgoing ? 1 - t : t;
      dy = 0;
    } else {
      final e = Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
      if (outgoing) {
        opacity = 1 - (t / 0.6).clamp(0.0, 1.0);
        dy = -TopBarMetro.travel * e;
      } else {
        opacity = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
        dy = TopBarMetro.travel * (1 - e);
      }
    }
    final face = KeyedSubtree(
      key: ValueKey('top-bar-metro-face-$index'),
      child: child,
    );
    // The hidden face keeps its layout (the bar's height is the taller
    // face) but is not read by a screen reader.
    final body = ExcludeSemantics(excluding: opacity < 0.5, child: face);
    return Opacity(
      opacity: opacity,
      child: Transform.translate(offset: Offset(0, dy), child: body),
    );
  }
}
