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

  /// Owner (after TestFlight 92: "calm and nice"): each face stays 4.5 s,
  /// then a 600 ms ease-in-out metro slide (the old line slides up and
  /// fades out, the new one comes in from below); reduce motion: a 300 ms
  /// cross-fade. Was 1.6 s / 350 ms.
  static const Duration hold = Duration(milliseconds: 4500);
  static const Duration slide = Duration(milliseconds: 600);
  static const Duration fade = Duration(milliseconds: 300);
  static const Duration cycleHalf = Duration(milliseconds: 5100);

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
    const total = 5100.0 * 2;
    final ms = t * total;
    const hold = 4500.0;
    // The move ends with the half-cycle; reduce motion moves for 300 ms of
    // its 600 (the face then holds a little longer).
    final slide = reduced ? 300.0 : 600.0;
    final start = reduced ? hold + 300 : hold;
    if (ms < start) return 0;
    if (ms < start + slide) {
      return Curves.easeInOut.transform((ms - start) / slide);
    }
    if (ms < 5100 + start) return 1;
    if (ms < 5100 + start + slide) {
      return 1 + Curves.easeInOut.transform((ms - 5100 - start) / slide);
    }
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

  /// Face [index] at progress [p] (0..2): its vertical place as a part of
  /// its height (slide) or its opacity (reduce motion).
  Widget _face(int index, double p, bool fade, Widget child) {
    // Face 0: at 0 shown, slides to -1 by p = 1, comes from +1 back to 0 by
    // p = 2. Face 1: comes from +1 to 0 by p = 1, goes to -1 by p = 2.
    final double dy;
    if (index == 0) {
      dy = p <= 1 ? -p : 2 - p;
    } else {
      dy = 1 - p;
    }
    final shown = (1 - dy.abs()).clamp(0.0, 1.0);
    final face = KeyedSubtree(
      key: ValueKey('top-bar-metro-face-$index'),
      child: child,
    );
    // The hidden face keeps its layout (the bar's height is the taller
    // face) but is not read by a screen reader.
    final body = ExcludeSemantics(excluding: shown < 0.5, child: face);
    if (fade) return Opacity(opacity: shown, child: body);
    // The old line fades out as it slides up; the new one fades in.
    return Opacity(
      opacity: shown,
      child: FractionalTranslation(translation: Offset(0, dy), child: body),
    );
  }
}
