// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

/// The push (the owner's words are in [PushChain]): the list goes down with
/// the sheet in one piece; the chosen ride's frame is stuck when it reaches
/// the payment line, and the cards over it go under the sheet's top, a little
/// hold and a light tick each. Opening is the same way back. A tap on a ride
/// moves nothing.
///
/// ONE place holds both positions: below the full stop the list's own scroll
/// is always 0 and [PushChain.lift] says how far the rows are drawn over their
/// own places; at full the rows are in their own places and the scroll says
/// it. The change from one to the other is made in one frame and is not seen.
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
      push.chain
        ..clear()
        ..forget();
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
      _r5.edge.value = 0;
      _pushTick(rows, lift: push.home, px: px, silent: true);
      _drawPush(rows.length, media);
      return;
    }
    if (push.full) {
      // The list's scroll becomes the rows' lift, in this very frame.
      push.full = false;
      push.home = position.pixels;
      push.ownHome = true;
      push.chain.clear();
      // The cards the rider scrolled away at full: no ticks for them.
      _pushTick(rows, lift: push.home, px: px, silent: true);
      push.px = full;
      // How far its frame is under the line with the sheet still at full
      // (this frame may already be further down).
      push.under = (
        by: math.max(
          0,
          top +
              _chosenHeight(rows[chosen].height, media, full) -
              push.home -
              (full - _footerHeight(media) - _pushHeader() - _v38ListTop),
        ),
        at: full,
      );
      if (push.home != 0) position.forcePixels(0);
    } else if (position.pixels != 0 && !_fingerOnSheet) {
      position.forcePixels(0);
    }
    // A tap moves nothing: the list keeps the lift it has. From there the
    // new choice is stuck when IT reaches the line, and while the sheet opens
    // the list goes back to its own place.
    if (other) {
      push.ownHome = false;
      push.base = (lift: push.chain.lift, at: px);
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
    var base = kept == null
        ? push.home
        : push.home + (kept.lift - push.home) * part;
    // The chosen ride stands over the list's top edge (the list was scrolled
    // on): while the sheet closes the list comes down with it, softly, so it
    // is in view long before the low stop.
    final hidden = base - top;
    if (hidden > 0) {
      final from = kept?.at ?? full;
      final way = ((from - px) / math.max(1, (from - low) * 0.6)).clamp(
        0.0,
        1.0,
      );
      base -= hidden * Curves.easeInOut.transform(way);
    }
    // How much the frame's lower edge would be under the line, with the sheet
    // drawn [held] higher than the finger has it.
    double underLine(double held) =>
        media.size.height -
        px -
        held +
        _pushHeader() +
        _v38ListTop +
        top +
        _chosenHeight(rows[chosen].height, media, px + held) -
        _payLineAt(media, px + held);
    var stuck = underLine(0);
    var soften = 0.0;
    // Chosen while it was half under the payment part: it stays there (a tap
    // moves nothing) and comes up onto the line softly while the sheet closes.
    final under = push.under ??= (by: math.max(0.0, stuck - base), at: px);
    if (under.by > 0) {
      // A ride scrolled far below the view is in view at the middle stop.
      final toMiddle = under.at - _midSheet(media);
      final soft = under.by * 1.2 + 30;
      final span = toMiddle > 24 ? math.min(soft, toMiddle) : soft;
      final way = ((under.at - px) / span).clamp(0.0, 1.0);
      soften = under.by * (1 - Curves.easeInOut.transform(way));
      stuck -= soften;
    }
    push.chain.move(
      base: base,
      stuck: stuck,
      sheet: full - px,
      pushes: chosen > 0,
    );
    _pushTick(rows, lift: push.chain.lift, px: px, silent: other);
    push.chain.drawnStuckAt(underLine(_pushHold()) - soften);
    final lift = push.chain.lift;
    _r5.under.value = px > low + 2 && lift > rows.first.at + 1;
    // At the low stop only the chosen card shows: the edge comes down over the
    // foot of the card above it, up to the chosen one's frame (less a hair:
    // rounding to whole pixels never cuts the frame).
    final last = (1 - (px - low) / 24).clamp(0.0, 1.0);
    _r5.edge.value = chosen == 0 ? 0 : (_v38ListTop - 0.4) * last;
    _drawPush(rows.length, media);
    // Rows that change their height (another choice takes its frame and its
    // badge) are read again once they are laid out.
    if (other) push.looks = 40;
    if (!listEquals(rows, push.seen)) {
      push.seen = rows;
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

  /// Where the payment line is on the screen, for a sheet [drawn] high
  /// ([_footer] draws it there).
  double _payLineAt(MediaQueryData media, double drawn) {
    final mid = _midValue(media);
    final low = _minSheet(media);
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

  /// One light tick when the chosen card comes onto the line and begins to
  /// push, and one for each card that goes under the sheet's top or comes back,
  /// while the sheet moves ([silent]: a tap or the list's own scroll).
  /// More in one frame are one. The web has none, nor has reduce motion.
  void _pushTick(
    List<({double at, double height})> rows, {
    required double lift,
    required double px,
    required bool silent,
  }) {
    final push = _r5.push;
    final still = push.px == px;
    push.px = px;
    final crossed = push.chain.crossed({
      for (var i = 0; i < rows.length; i++)
        if (_r5.swapItems[i] != null)
          i: _v38ListTop + rows[i].at + rows[i].height / 2 - lift,
    });
    final landed = push.landings != push.chain.landings;
    push.landings = push.chain.landings;
    if ((crossed == 0 && !landed) || silent || still || kIsWeb) return;
    if (MoveraMotion.reduced(context)) return;
    HapticFeedback.selectionClick();
  }

  /// The list's lift goes to the screen, on whole pixels.
  void _drawPush(int count, MediaQueryData media) {
    final px = media.devicePixelRatio;
    final dy = -(_r5.push.chain.lift * px).roundToDouble() / px;
    final moves = <int, double>{
      if (dy != 0)
        for (var i = 0; i < count; i++) i: dy,
    };
    final was = _r5.swaps.value;
    if (was.into != null || !mapEquals(was.moves, moves)) {
      _r5.swaps.value = (into: null, moves: moves);
    }
    // The touch is felt as long as the sheet is held; let go, it is gone.
    final chain = _r5.push.chain;
    final felt = chain.hold <= 0 ? 0.0 : _pushHold() / chain.hold;
    _r5.press.value = chain.force * felt > 0.01 ? chain.force * felt : 0;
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

  /// The chosen card's height under a sheet [sheet] high. Its description and
  /// its badge come in towards full, so the card laid out last ([laidOut]) is
  /// one frame behind; counted, its frame never leaves the line.
  double _chosenHeight(double laidOut, MediaQueryData media, double sheet) {
    final low = _lowCardHeight;
    if (low == null || _r5.fullCard <= 0) return laidOut;
    final down = _minSheet(media);
    final range = _maxSheet(media) - down;
    if (range <= 0) return laidOut;
    final slide = ((sheet - down) / range).clamp(0.0, 1.0);
    final mid = _midValue(media);
    final room = _noteRoom.transform(_DetailReveal(mid).transform(slide));
    final plain = low - _lowFoot;
    return plain +
        (_r5.fullCard - plain) * room +
        _chosenFoot(mid <= 0 ? 1.0 : (slide / mid).clamp(0.0, 1.0));
  }

  /// The chosen card's foot: 0 at the middle stop and above ([reveal] 1).
  double _chosenFoot(double reveal) =>
      (_lowFoot * (1 - reveal) * 100).roundToDouble() / 100;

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

/// final-set-v2: the chosen card is this much higher at its foot at LOW.
const double _lowFoot = 3.3;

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

  /// The list's lift at the last tap below full, and the sheet's height
  /// then; null: the list as it is under the sheet's top.
  ({double lift, double at})? base;

  /// [PushChain.landings] at the last look.
  int landings = 0;

  /// When the finger left the sheet; null: it is on it.
  Duration? lifted = Duration.zero;

  /// The sheet's height at the last look: a tick only while it moves.
  double? px;

  /// How far the chosen ride's frame was under the payment line when it was
  /// chosen, and the sheet's height then; null: not looked at yet.
  ({double by, double at})? under;

  /// The rows as they were laid out at the last look.
  List<({double at, double height})>? seen;

  /// How many more frames the chosen ride's place at full is looked after.
  int settle = 0;

  /// How many more frames the rows are read again after another choice.
  int looks = 0;

  /// How many looks in a row found every row with the same height.
  int still = 0;

  final Map<String, Element> slots = {};
}

/// The chosen card has a light shadow while it pushes.
class _PushShadow extends StatelessWidget {
  const _PushShadow({required this.press, required this.child});

  /// Null: a card that is not chosen.
  final ValueListenable<double>? press;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: press ?? const AlwaysStoppedAnimation<double>(0),
    builder: (context, press, child) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_v38Radius),
        boxShadow: press == 0
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18 * press),
                  blurRadius: 12 * press,
                  offset: Offset(0, -4 * press),
                ),
              ],
      ),
      child: child,
    ),
    child: child,
  );
}

/// The list's upper edge: 0, and at the low stop as far down as the chosen
/// card's frame ([_SelectRideR5.edge]).
class _ListEdge extends CustomClipper<Rect> {
  _ListEdge(this.edge) : super(reclip: edge);

  final ValueListenable<double> edge;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, edge.value, size.width, size.height);

  @override
  bool shouldReclip(_ListEdge old) => old.edge != edge;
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
