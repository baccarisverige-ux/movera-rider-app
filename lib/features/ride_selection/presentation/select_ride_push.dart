// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

/// The push (owner 2026-12-23, his words in [PushChain]): the list goes down
/// with the sheet; the chosen ride's frame is stuck when it reaches the
/// payment line, and the rows over it come down onto it, touch by touch.
/// Opening is the same way back. A tap on a ride moves nothing.
///
/// ONE place holds both positions: below the full stop the list's own scroll
/// is always 0 and [PushChain.lifts] says how far each row is drawn over its
/// own place; at full the rows are in their own places and the scroll says
/// it. The change from one to the other is made in one frame and is not seen.
///
/// Reduce motion keeps the old swap ([_r5SwapSelected]).
extension _SelectRidePush on _SelectRideState {
  /// The finger moves the sheet now, wherever it is laid on it.
  bool get _fingerOnSheet => _sheetFingerDown || _headerDragging;

  void _pushSelected({bool again = false}) {
    final media = _media;
    final scroll = _r5.scroll;
    if (media == null || scroll == null || !scroll.hasClients) return;
    if (!_sheetController.isAttached) return;
    final push = _r5.push;
    final position = scroll.positions.last;
    final chosen = _r5.swapItems.indexOf(_selection.selectedRideId);
    final rows = _pushRows(position);
    if (chosen < 0 || rows == null || chosen >= rows.length) return;

    final list = _r5.swapItems.join('|');
    if (push.list != list) {
      // Other rows, or another order: each row is in its own place first.
      push.list = list;
      push.slots.clear();
      push.base = null;
      push.chain.clear();
    }
    final other = push.chosen != chosen;
    push.chosen = chosen;

    final px = _sheetController.pixels;
    final low = _minSheet(media);
    // Without a status bar (the web) the full stop is counted 4 pt higher than
    // the screen: the sheet is full when it fills the screen.
    final full = math.min(_maxSheet(media), media.size.height);
    if (full <= low) return;

    // Room under the view: a row whose own place is under the sheet's lower
    // edge is only painted when the view reaches it. Set before a slide, so
    // no frame of a slide lays the list out again.
    final top = rows[chosen].at;
    final room = chosen == 0 && push.home == 0
        ? 0.0
        : ((top + rows[chosen].height + 40) / 80).ceilToDouble() * 80;
    if (room > _r5.swapRoom.value) _r5.swapRoom.value = room;

    if (px >= full - 0.2) {
      if (!push.full) {
        push.full = true;
        push.settle = push.ownHome ? 0 : 4;
        final home = push.home.clamp(0.0, position.maxScrollExtent);
        push.chain.clear();
        if ((position.pixels - home).abs() > 0.05) position.forcePixels(home);
      }
      if (push.settle > 0) {
        // The chips' row has its whole height only now: the chosen ride is
        // still whole over the payment line.
        push.settle--;
        final need = _pushNeeded(
          media,
          rows[chosen],
          full,
        ).clamp(0.0, position.maxScrollExtent);
        if (position.pixels < need - 0.5) position.forcePixels(need);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _pushSelected(again: true);
        });
      }
      push.home = position.pixels;
      push.ownHome = true;
      push.base = null;
      _r5.under.value = false;
      _drawPush(rows.length, chosen, media, glide: false);
      return;
    }
    if (push.full) {
      // The list's scroll becomes the rows' lift, in this very frame.
      push.full = false;
      push.home = position.pixels;
      push.ownHome = true;
      push.chain.clear();
      // How far its frame is under the line with the sheet still at full
      // (this frame may already be further down).
      push.under = (
        by: math.max(
          0,
          top +
              rows[chosen].height -
              push.home -
              (full - _footerHeight(media) - _pushHeader() - _v38ListTop),
        ),
        at: full,
      );
      if (push.home != 0) position.forcePixels(0);
    } else if (position.pixels != 0 && !_fingerOnSheet) {
      position.forcePixels(0);
    }
    // A tap moves nothing: every row keeps the lift it has. From there the
    // new choice is stuck when IT reaches the line, and while the sheet opens
    // the rows go back to their own places.
    if (other) {
      push.ownHome = false;
      if (push.chain.lifts.length == rows.length) {
        push.base = (lifts: [...push.chain.lifts], at: px);
      }
      push.under = null;
    }
    if (px <= low + 0.5) {
      // CHOOSE-RIDE-REDESIGN R-5 (kept): after the low stop the list starts at
      // its top again, or as little lower as the chosen ride needs.
      push.base = null;
      push.under = (by: 0, at: px);
      push.home = 0;
      push.ownHome = false;
    }
    if (!push.ownHome) {
      push.home = math.min(
        math.max(push.home, _pushNeeded(media, rows[chosen], full)),
        top,
      );
    }
    final kept = push.base;
    final part = kept == null || full - kept.at < 1
        ? 0.0
        : ((full - px) / (full - kept.at)).clamp(0.0, 1.0);
    final base = [
      for (var i = 0; i < rows.length; i++)
        kept == null
            ? push.home
            : push.home + (kept.lifts[i] - push.home) * part,
    ];
    // The chosen ride stands over the list's top edge (the list was scrolled
    // on): while the sheet closes the list comes down with it, softly, so it
    // is in view long before the low stop.
    final hidden = base[chosen] - top;
    if (hidden > 0) {
      final from = kept?.at ?? full;
      final way = ((from - px) / math.max(1, (from - low) * 0.6)).clamp(
        0.0,
        1.0,
      );
      final down = hidden * Curves.easeInOut.transform(way);
      for (var i = 0; i < base.length; i++) {
        base[i] -= down;
      }
    }
    // How much the frame's lower edge would be under the line.
    final frame =
        media.size.height -
        px +
        _pushHeader() +
        _v38ListTop +
        top +
        rows[chosen].height;
    var stuck = frame - _payLineAt(media);
    // Chosen while it was half under the payment part: it stays there (a tap
    // moves nothing) and comes up onto the line softly while the sheet closes.
    final under = push.under ??= (
      by: math.max(0.0, stuck - base[chosen]),
      at: px,
    );
    if (under.by > 0) {
      // A ride scrolled far below the view is in view at the middle stop.
      final toMiddle = under.at - _midSheet(media);
      final soft = under.by * 1.2 + 30;
      final span = toMiddle > 24 ? math.min(soft, toMiddle) : soft;
      final way = ((under.at - px) / span).clamp(0.0, 1.0);
      stuck -= under.by * (1 - Curves.easeInOut.transform(way));
    }
    push.chain.move(
      base: base,
      chosen: chosen,
      gaps: _pushGaps(rows, chosen),
      stuck: stuck,
      sheet: full - px,
      tuck: (1 - (px - low) / 60).clamp(0.0, 1.0),
      edge: _v38ListTop + 1,
    );
    push.chain.drawnHeldBack(_pushHold());
    _r5.under.value =
        px > low + 2 && push.chain.lifts.first > rows.first.at + 1;
    _drawPush(rows.length, chosen, media, glide: false);
    if (push.felt != push.chain.touches) {
      push.felt = push.chain.touches;
      // One light tap a touch; the web has none.
      if (!kIsWeb) HapticFeedback.selectionClick();
    }
    // Rows that change their height (the description, the badge; another
    // choice takes its frame a while) are read again once they are laid out.
    if (other) push.looks = 40;
    if (!listEquals(rows, push.seen) || push.foot != _r5.foot.value) {
      // The frame's own growth (3.3 pt at the low stop) takes 340 ms.
      push.seen = rows;
      push.foot = _r5.foot.value;
      push.looks = 40;
      push.still = 0;
    } else {
      push.still++;
    }
    if (!again || push.looks > 0) {
      if (push.looks > 0) push.looks--;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _pushSelected(again: true);
        if (_r5.push.looks <= 1 || _r5.push.still == 3) _measureListEnd();
      });
    }
  }

  /// Where the payment line is on the screen, for the sheet where it is
  /// ([_footer] draws it there).
  double _payLineAt(MediaQueryData media) {
    final mid = _midValue(media);
    final low = _minSheet(media);
    // The footer goes by the drawn sheet.
    final drawn = _sheetController.pixels + _pushHold();
    final slide = (drawn - low) / (_maxSheet(media) - low);
    final t = mid <= 0 ? 1.0 : (slide / mid).clamp(0.0, 1.0);
    return media.size.height - _footerHeight(media) + _payLineDown(media, t);
  }

  /// The sheet's fixed top over the list: the grab line's row and the chips.
  double _pushHeader() {
    final body = _r5.bodyKey.currentContext?.findRenderObject();
    final list = _r5.listKey.currentContext?.findRenderObject();
    if (body is! RenderBox || list is! RenderBox) return _handleRow;
    if (!body.hasSize || !list.hasSize) return _handleRow;
    return body.size.height - list.size.height;
  }

  /// Each row's lift goes to the screen, on whole pixels.
  void _drawPush(
    int count,
    int chosen,
    MediaQueryData media, {
    required bool glide,
  }) {
    final chain = _r5.push.chain;
    final px = media.devicePixelRatio;
    double drawn(int i) {
      final lift = i < chain.lifts.length ? chain.lifts[i] : 0.0;
      return -(lift * px).roundToDouble() / px;
    }

    final moves = <int, double>{
      for (var i = 0; i < count; i++)
        if (drawn(i) != 0) i: drawn(i),
    };
    if (glide) _r5.push.turn++;
    final next = (into: _r5.push.turn, moves: moves);
    final was = _r5.swaps.value;
    if (was.into != next.into || !mapEquals(was.moves, next.moves)) {
      _r5.swaps.value = next;
    }
    // The touch is felt as long as the sheet is held; let go, it is gone.
    final felt = chain.hold <= 0 ? 0.0 : _pushHold() / chain.hold;
    final press = {
      for (var i = 0; i <= chosen; i++)
        if (chain.pressOn(i) * felt > 0.01) i: chain.pressOn(i) * felt,
    };
    if (!mapEquals(press, _r5.press.value)) _r5.press.value = press;
  }

  /// How far the sheet is drawn behind the finger now: only while a finger
  /// moves it; after the lift it is gone within a few frames.
  double _pushHold() {
    if (MoveraMotion.reduced(context)) return 0;
    final push = _r5.push;
    // Nothing is held at the stops.
    final media = _media!;
    final px = _sheetController.pixels;
    final held =
        push.chain.hold *
        math.min(
          ((px - _minSheet(media)) / 24).clamp(0.0, 1.0),
          ((math.min(_maxSheet(media), media.size.height) - px) / 8).clamp(
            0.0,
            1.0,
          ),
        );
    if (_fingerOnSheet) {
      push.lifted = null;
      return held;
    }
    final since = push.lifted ??= _frameTime;
    final gone = (_frameTime - since).inMicroseconds / 160000;
    return gone >= 1 ? 0 : held * (1 - gone);
  }

  /// The rows as they are laid out in the list, without any move: place and
  /// height. Null: not laid out yet.
  List<({double at, double height})>? _pushRows(ScrollPosition position) {
    final view = position.context.notificationContext;
    if (view == null) return null;
    final rows = <({double at, double height})>[];
    for (var i = 0; i < _r5.swapItems.length; i++) {
      final slot = _slotOf(i, view);
      if (slot == null) break;
      RenderObject? box = slot.findRenderObject();
      while (box != null &&
          box.parentData is! SliverMultiBoxAdaptorParentData) {
        box = box.parent;
      }
      if (box is! RenderBox || !box.hasSize) break;
      final at =
          (box.parentData! as SliverMultiBoxAdaptorParentData).layoutOffset;
      if (at == null) break;
      rows.add((at: at, height: box.size.height));
    }
    return rows.isEmpty ? null : rows;
  }

  Element? _slotOf(int item, BuildContext view) {
    final key = _slotKey(item);
    final known = _r5.push.slots[key];
    if (known != null && known.mounted) return known;
    final found = _findKeyed(view, ValueKey(key));
    if (found != null) _r5.push.slots[key] = found;
    return found;
  }

  /// Every row's slot, for a tap ([_PushTaps]).
  Iterable<Element> _rowSlots() sync* {
    final scroll = _r5.scroll;
    if (scroll == null || !scroll.hasClients) return;
    final view = scroll.positions.last.context.notificationContext;
    if (view == null) return;
    for (var i = 0; i < _r5.swapItems.length; i++) {
      final slot = _slotOf(i, view);
      if (slot != null) yield slot;
    }
  }

  String _slotKey(int item) =>
      'select-ride-slot-${_r5.swapItems.elementAtOrNull(item) ?? 'h$item'}';

  /// The empty space under each row over the chosen one, from the rows' own
  /// padding. The heading is one part with the row under it.
  List<double> _pushGaps(List<({double at, double height})> rows, int chosen) =>
      [
        for (var i = 0; i < chosen; i++)
          if (_r5.swapItems[i] == null)
            0.0
          else
            math.max(
              0.0,
              rows[i + 1].at -
                  rows[i].at -
                  rows[i].height +
                  _v38RowPadding.bottom +
                  _v38Border +
                  (_r5.swapItems[i + 1] == null
                      ? _v38HeadingTop
                      : i + 1 == chosen
                      ? 0
                      : _v38RowPadding.top + _v38Border) -
                  _v38PushTouch,
            ),
      ];

  /// How far the list must stand up, with the sheet [sheet] high, to show the
  /// chosen ride whole over the pay row.
  double _pushNeeded(
    MediaQueryData media,
    ({double at, double height}) row,
    double sheet,
  ) {
    final view = sheet - _footerHeight(media) - _pushHeader() - _v38ListTop;
    return math.max(0, row.at + row.height - view);
  }
}

/// What the push keeps between two frames.
class _PushState {
  final PushChain chain = PushChain();

  /// The sheet is at full: the rows are in their own places.
  bool full = true;

  /// The chosen row's lift (or the list's scroll) at full.
  double home = 0;

  /// [home] is the place the rider left the list at.
  bool ownHome = true;
  int? chosen;
  String? list;

  /// Every row's lift at the last tap below full, and the sheet's height
  /// then; null: the list as it is under the sheet's top.
  ({List<double> lifts, double at})? base;

  /// One more for every other choice below full: those glide.
  int turn = 0;

  /// How far the chosen ride's frame was under the payment line when it was
  /// chosen, and the sheet's height then; null: not looked at yet.
  ({double by, double at})? under;

  /// The chosen row's foot at the last look.
  double foot = 0;

  /// The rows as they were laid out at the last look.
  List<({double at, double height})>? seen;

  /// How many more frames the chosen ride's place at full is looked after.
  int settle = 0;

  /// How many more frames the rows are read again after another choice.
  int looks = 0;

  /// How many looks in a row found every row with the same height.
  int still = 0;

  /// The touches the finger has felt.
  int felt = 0;

  /// When the finger left the sheet; null: it is on it.
  Duration? lifted = Duration.zero;
  final Map<String, Element> slots = {};
}

/// A row that comes down onto the next gives a little (3 % at most); the ride
/// on the line has a light shadow.
class _PushPress extends StatelessWidget {
  const _PushPress({
    required this.press,
    required this.item,
    required this.chosen,
    required this.child,
  });

  final ValueListenable<Map<int, double>> press;
  final int item;
  final bool chosen;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: press,
    builder: (context, press, child) {
      final own = press[item] ?? 0;
      final any = chosen
          ? press.values.fold<double>(0, (a, b) => math.max(a, b))
          : 0.0;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_v38Radius),
          boxShadow: any == 0
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18 * any),
                    blurRadius: 12 * any,
                    offset: Offset(0, -4 * any),
                  ),
                ],
        ),
        child: Transform(
          // It stands on the line, or on the row under it.
          alignment: Alignment.bottomCenter,
          transform: Matrix4.diagonal3Values(1, 1 - 0.03 * own, 1),
          child: child,
        ),
      );
    },
    child: child,
  );
}

/// Draws [child] moved down by [dy]. A swap (a new [step]: the chosen row
/// took another place) animates; other changes, like the chosen row
/// following the pay row as the sheet moves, follow at once (an animation
/// restarted every frame would trail behind).
class _SwapMove extends StatefulWidget {
  const _SwapMove({
    required this.dy,
    required this.step,
    required this.duration,
    required this.child,
  });

  final double dy;
  final int? step;
  final Duration duration;
  final Widget child;

  @override
  State<_SwapMove> createState() => _SwapMoveState();
}

class _SwapMoveState extends State<_SwapMove>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );
  late double _from = widget.dy, _to = widget.dy;

  double get _now =>
      _from + (_to - _from) * Curves.easeInOutCubic.transform(_run.value);

  @override
  void didUpdateWidget(_SwapMove old) {
    super.didUpdateWidget(old);
    _run.duration = widget.duration;
    if (widget.dy == _to) return;
    if (widget.step != old.step && widget.duration > Duration.zero) {
      _from = _now;
      _to = widget.dy;
      _run.forward(from: 0);
    } else {
      // Follow: keep a running swap's progress, aim it at the new place.
      if (!_run.isAnimating) _from = widget.dy;
      _to = widget.dy;
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    builder: (context, child) => _RowMove(dy: _now, child: child),
    child: widget.child,
  );
}

/// Taps go to the row that is DRAWN under the finger. A list looks for a tap
/// in its rows' own places only, so a row drawn somewhere else would not
/// answer. The list itself is asked too: it takes the drags.
class _PushTaps extends SingleChildRenderObjectWidget {
  const _PushTaps({required this.rows, super.child});

  /// The rows' slots.
  final Iterable<Element> Function() rows;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPushTaps(rows);

  @override
  void updateRenderObject(BuildContext context, _RenderPushTaps box) =>
      box.rows = rows;
}

class _RenderPushTaps extends RenderProxyBox {
  _RenderPushTaps(this.rows);

  Iterable<Element> Function() rows;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final row in rows()) {
      if (!row.mounted) continue;
      final box = row.findRenderObject();
      if (box is! _RenderRowMove || !box.attached || !box.hasSize) continue;
      if (box.dy == 0) continue; // in its own place: the list finds it
      final hit = result.addWithPaintTransform(
        transform: box.getTransformTo(this),
        position: position,
        hitTest: box.hitWhereDrawn,
      );
      if (hit) break;
    }
    return super.hitTestChildren(result, position: position);
  }
}

/// Draws a row [dy] away from its own place. A tap finds it there by
/// [hitWhereDrawn] only: through the list it would be found a second time
/// where the two places lie over each other.
class _RowMove extends SingleChildRenderObjectWidget {
  const _RowMove({required this.dy, super.child});

  final double dy;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRowMove(dy);

  @override
  void updateRenderObject(BuildContext context, _RenderRowMove box) =>
      box.dy = dy;
}

class _RenderRowMove extends RenderTransform {
  _RenderRowMove(double dy)
    : _dy = dy,
      super(transform: Matrix4.translationValues(0, dy, 0));

  double get dy => _dy;
  double _dy;
  set dy(double value) {
    if (value == _dy) return;
    _dy = value;
    transform = Matrix4.translationValues(0, value, 0);
  }

  bool hitWhereDrawn(BoxHitTestResult result, Offset position) =>
      super.hitTest(result, position: position);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _dy == 0 && super.hitTest(result, position: position);
}
