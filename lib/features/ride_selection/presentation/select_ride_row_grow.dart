part of 'select_ride.dart';

/// New rider design (owner 2027-01-02, his film category.mp4): at the middle
/// stop a row is 82 high and shows no description; at full it is 102 with
/// its description. The chosen car always shows everything, at every stop.
extension _SelectRideRowGrow on _SelectRideState {
  /// The description's room as it is laid out (large text: more).
  double _noteRoomOf(MediaQueryData media) =>
      media.textScaler.scale(_v38NoteRoom);

  /// How many rides the list shows now.
  int _rideCount() => _r5.swapItems.where((id) => id != null).length;

  /// The chosen car's card has a badge line.
  bool get _chosenHasBadge {
    final ride = _selectedRideOrNull;
    return ride != null && _badgeOf(ride) != null;
  }

  /// The sheet moved: the rows' room for it, before the push counts.
  void _syncRowGrow(MediaQueryData media) {
    final low = _minSheet(media);
    final range = _maxSheet(media) - low;
    if (range <= 0) return;
    final slide = ((_sheetController.pixels - low) / range).clamp(0.0, 1.0);
    final up = _aboveMiddle(_midValue(media), slide);
    final grow = RowGrow.at(up, before: _r5.grow.value);
    _r5.grow.value = math.max(grow, _growToFill(media));
  }

  /// A list that is about as long as the sheet: the rows open at least as far
  /// as the sheet needs, so no empty space comes under the last one.
  double _growToFill(MediaQueryData media) {
    final list = _r5.listEnd;
    if (list == null || list.full - list.middle < 1) return 0;
    final view = _pushView(media, _sheetController.pixels);
    return ((view - list.middle) / (list.full - list.middle)).clamp(0.0, 1.0);
  }

  /// The rows as they are laid out, counted for another [grow]: the push
  /// never lags a frame behind the rows over the chosen one.
  List<({double at, double height})> _rowsAt(
    List<({double at, double height})> laid,
    MediaQueryData media,
    double grow,
  ) {
    final more = _noteRoomOf(media) * (grow - _r5.laidGrow);
    if (more == 0) return laid;
    var moved = 0.0;
    return [
      for (var i = 0; i < laid.length; i++)
        () {
          final id = _r5.swapItems[i];
          final own = id == null || id == _selection.selectedRideId
              ? 0.0
              : more;
          final row = (at: laid[i].at + moved, height: laid[i].height + own);
          moved += own;
          return row;
        }(),
    ];
  }

  /// The same place of the list in other rows: [y] in [from] is where in
  /// [to]?
  static double _samePlace(
    double y,
    List<({double at, double height})> from,
    List<({double at, double height})> to,
  ) {
    for (var i = from.length - 1; i >= 0; i--) {
      if (y < from[i].at) continue;
      final part = y - from[i].at;
      return to[i].at +
          (part > from[i].height
              ? part - from[i].height + to[i].height
              : math.min(part, to[i].height));
    }
    return y;
  }
}

/// How far the sheet is from the middle stop ([mid], 0) to full (1).
double _aboveMiddle(double mid, double slide) =>
    mid >= 1 ? 0 : ((slide - mid) / (1 - mid)).clamp(0.0, 1.0);

/// [_aboveMiddle] as an animation of the sheet.
class _AboveMiddle extends Animatable<double> {
  const _AboveMiddle(this.mid);

  final double mid;

  @override
  double transform(double t) => _aboveMiddle(mid, t);
}

/// How far the descriptions' room is open, by how far the sheet is from the
/// middle stop to full, measured in the film frame by frame: on the way up
/// it opens near full, on the way down it closes near the middle stop. In
/// between it stays as it is, so a finger that turns back never makes a
/// jump.
abstract final class RowGrow {
  static const List<(double, double)> _opens = [
    (0.65, 0),
    (0.762, 0.06),
    (0.815, 0.15),
    (0.859, 0.29),
    (0.893, 0.42),
    (0.919, 0.53),
    (0.939, 0.63),
    (0.954, 0.71),
    (0.965, 0.77),
    (0.974, 0.82),
    (0.987, 0.90),
    (0.996, 0.96),
    (1, 1),
  ];
  static const List<(double, double)> _closes = [
    (0.02, 0),
    (0.029, 0.05),
    (0.05, 0.20),
    (0.088, 0.33),
    (0.151, 0.47),
    (0.227, 0.74),
    (0.32, 0.95),
    (0.37, 1),
  ];
  static const List<(double, double)> _words = [
    (0, 0),
    (0.029, 0.16),
    (0.05, 0.25),
    (0.088, 0.35),
    (0.151, 0.49),
    (0.227, 0.58),
    (0.32, 0.88),
    (0.37, 1),
  ];

  /// The room at [up], coming from the room [before].
  static double at(double up, {required double before}) =>
      before.clamp(_on(_opens, up), _on(_closes, up));

  /// The most the words may be seen at [up], on the way down.
  static double words(double up) => _on(_words, up);

  static double _on(List<(double, double)> line, double x) {
    if (x <= line.first.$1) return line.first.$2;
    for (var i = 1; i < line.length; i++) {
      final (x1, y1) = line[i];
      if (x > x1) continue;
      final (x0, y0) = line[i - 1];
      return y0 + (y1 - y0) * (x - x0) / (x1 - x0);
    }
    return line.last.$2;
  }
}

/// A row's description: its room follows [grow], its words come in when the
/// sheet stands at full and go as it leaves ([RowGrow]).
class _NoteRoom extends StatelessWidget {
  const _NoteRoom({
    required this.pick,
    required this.grow,
    required this.up,
    required this.onLaid,
    required this.child,
  });

  /// 1: this ride is chosen, its description stands open ([_Picked]).
  final double pick;

  final ValueListenable<double> grow;
  final Animation<double> up;
  final ValueChanged<double> onLaid;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: grow,
    builder: (context, grow, child) {
      final room = math.max(grow, pick);
      return ExcludeSemantics(
        excluding: room == 0,
        child: _RoomBox(room: room, onLaid: () => onLaid(grow), child: child),
      );
    },
    child: _LateWords(pick: pick, up: up, child: child),
  );
}

/// How far a ride is the chosen one (0 to 1): another choice opens and closes
/// the cards' extra lines softly, so no car jumps. Reduce motion: at once.
class _Picked extends StatelessWidget {
  const _Picked({super.key, required this.chosen, required this.builder});

  final bool chosen;
  final Widget Function(double pick) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: chosen ? 1 : 0),
    duration: MoveraMotion.of(context, const Duration(milliseconds: 260)),
    curve: Curves.easeInOutCubic,
    builder: (_, pick, _) => builder(pick),
  );
}

class _LateWords extends StatefulWidget {
  const _LateWords({required this.pick, required this.up, required this.child});

  final double pick;

  final Animation<double> up;
  final Widget child;

  @override
  State<_LateWords> createState() => _LateWordsState();
}

class _LateWordsState extends State<_LateWords>
    with SingleTickerProviderStateMixin {
  /// The film: a short rest at full, then a third of a second.
  static const _rest = 200, _fade = 330;
  late final AnimationController _come = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _rest + _fade),
    value: widget.up.value >= 1 ? 1 : 0,
  );
  static const _late = Interval(_rest / (_rest + _fade), 1);

  @override
  void initState() {
    super.initState();
    widget.up.addListener(_follow);
  }

  @override
  void didUpdateWidget(_LateWords old) {
    super.didUpdateWidget(old);
    if (old.up == widget.up) return;
    old.up.removeListener(_follow);
    widget.up.addListener(_follow);
    _follow();
  }

  void _follow() {
    final up = widget.up.value;
    if (up >= 1) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _come.value = 1;
      } else if (!_come.isAnimating && _come.value < 1) {
        _come.forward();
      }
    } else if (up <= 0) {
      _come.value = 0;
    } else if (_come.isAnimating) {
      _come.stop();
    }
  }

  @override
  void dispose() {
    widget.up.removeListener(_follow);
    _come.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([_come, widget.up]),
    builder: (context, child) => Opacity(
      opacity: math.max(
        widget.pick,
        math.min(_late.transform(_come.value), RowGrow.words(widget.up.value)),
      ),
      child: child,
    ),
    child: widget.child,
  );
}

/// [child] in [room] of its height (0 to 1), from its top; it says what it
/// was laid out with.
class _RoomBox extends SingleChildRenderObjectWidget {
  const _RoomBox({required this.room, required this.onLaid, super.child});

  final double room;
  final VoidCallback onLaid;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRoomBox(room, onLaid);

  @override
  void updateRenderObject(BuildContext context, _RenderRoomBox box) => box
    ..onLaid = onLaid
    ..room = room;
}

class _RenderRoomBox extends RenderProxyBox {
  _RenderRoomBox(this._room, this.onLaid);

  VoidCallback onLaid;
  double _room;
  set room(double value) {
    if (value == _room) return;
    _room = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(
      Size(child!.size.width, child!.size.height * _room),
    );
    onLaid();
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(width) * _room;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(width) * _room;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_room == 0) return;
    if (_room == 1) {
      super.paint(context, offset);
      return;
    }
    context.pushClipRect(
      needsCompositing,
      offset,
      Offset.zero & size,
      super.paint,
    );
  }
}
