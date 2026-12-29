import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/features/support/presentation/support_robot.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// How a conversation with support begins: the order and the times of the
/// approved film get-help-ride-3.mp4 (owner 2026-12-25), in seconds, in the
/// look of chat-2.

/// A clock that counts seconds from 0 to [end]. It keeps its pace when the
/// phone asks for less motion: the order stays, only the movement goes.
AnimationController supportClock(TickerProvider vsync, double end) =>
    AnimationController(
      vsync: vsync,
      upperBound: end,
      duration: Duration(milliseconds: (end * 1000).round()),
      animationBehavior: AnimationBehavior.preserve,
    );

double _part(double x) => x.clamp(0.0, 1.0);

/// Fast first, then slow.
double _ease(double x) => 1 - math.pow(1 - _part(x), 3).toDouble();

/// Slow, fast, slow.
double _glide(double x) {
  final p = _part(x);
  return p * p * (3 - 2 * p);
}

/// A little too far, then back.
double _spring(double x) {
  final left = _part(x) - 1;
  return 1 + 2.2 * left * left * left + 1.2 * left * left;
}

/// Comes up at [at]. Without a [clock] it is simply there.
class SupportPop extends StatelessWidget {
  const SupportPop({
    super.key,
    required this.clock,
    required this.at,
    required this.child,
    this.length = .45,
    this.origin = Alignment.bottomLeft,
    this.scales = true,
    this.grows = false,
  });

  final Animation<double>? clock;
  final double at;
  final double length;
  final Alignment origin;
  final bool scales;

  /// Its place opens as it comes, and moves what stands above it.
  final bool grows;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final time = clock;
    if (time == null) return child;
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: time,
      child: child,
      builder: (context, child) {
        final x = (time.value - at) / length;
        final seen = IgnorePointer(
          ignoring: x <= 0,
          child: Opacity(
            opacity: still ? (x > 0 ? 1 : 0) : _part(x * 2.5),
            child: Transform.translate(
              offset: Offset(0, still ? 0 : (1 - _ease(x)) * 11),
              child: Transform.scale(
                scale: still || !scales ? 1 : .88 + .12 * _spring(x),
                alignment: origin,
                child: child,
              ),
            ),
          ),
        );
        return grows
            ? _Room(part: still ? (x > 0 ? 1 : 0) : _glide(x), child: seen)
            : seen;
      },
    );
  }
}

/// Between [from] and the height of its child, by [part]; the child stands
/// at the top.
class _Room extends SingleChildRenderObjectWidget {
  const _Room({this.from = 0, required this.part, super.child});

  final double from;
  final double part;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderRoom(from, part);

  @override
  void updateRenderObject(BuildContext context, _RenderRoom object) =>
      object.move(from, part);
}

class _RenderRoom extends RenderProxyBox {
  _RenderRoom(this._from, this._now);

  double _from;
  double _now;

  void move(double from, double part) {
    if (from == _from && part == _now) return;
    _from = from;
    _now = part;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child!..layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(
        child.size.width,
        math.max(0, _from + (child.size.height - _from) * _now),
      ),
    );
  }
}

/// Movera writes: the picture and three dots from [dotsAt], then the bubble
/// at [bubbleAt]. Without a [clock] only the bubble.
class SupportWritten extends StatelessWidget {
  const SupportWritten({
    super.key,
    required this.clock,
    required this.dotsAt,
    required this.bubbleAt,
    required this.bubble,
    this.ai = false,
  });

  final bool ai;
  final Animation<double>? clock;
  final double dotsAt;
  final double bubbleAt;
  final Widget bubble;

  static const _dotsHigh = SupportLook.gap + 124 / 3;

  @override
  Widget build(BuildContext context) {
    final time = clock;
    if (time == null) return bubble;
    final still = MediaQuery.disableAnimationsOf(context);
    double way(double x) => still ? (x > 0 ? 1 : 0) : _glide(x);
    return AnimatedBuilder(
      animation: time,
      child: Semantics(
        container: true,
        liveRegion: true,
        child: SupportPop(clock: time, at: bubbleAt, child: bubble),
      ),
      builder: (context, child) {
        final t = time.value;
        final wait = t > dotsAt && t < bubbleAt;
        return _Room(
          from: _dotsHigh * way((t - dotsAt) / .35),
          part: way((t - bubbleAt) / .35),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Not heard before it is seen.
              ExcludeSemantics(excluding: t <= bubbleAt, child: child),
              if (wait)
                Positioned(
                  left: 0,
                  top: SupportLook.gap,
                  child: SupportPop(
                    clock: time,
                    at: dotsAt,
                    length: .35,
                    child: _Dots(clock: time, end: bubbleAt - .08, ai: ai),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The AI writes its answer: the robot and the dots, until the server has it.
class SupportAiWriting extends StatefulWidget {
  const SupportAiWriting({super.key, required this.name});

  final String name;

  @override
  State<SupportAiWriting> createState() => _SupportAiWritingState();
}

class _SupportAiWritingState extends State<SupportAiWriting>
    with SingleTickerProviderStateMixin, SupportWritingClock {
  @override
  bool get writes => true;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: '${widget.name} ${context.l10n.supportAiWriting}',
    child: Padding(
      padding: const EdgeInsets.only(top: SupportLook.gap),
      child: _Dots(clock: seconds, end: double.infinity, ai: true),
    ),
  );
}

/// The picture and three dots. They fade at [end].
class _Dots extends StatelessWidget {
  const _Dots({required this.clock, required this.end, this.ai = false});

  final Animation<double> clock;
  final double end;

  /// The AI writes: its robot.
  final bool ai;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, _) => Opacity(
          opacity: still ? 1 : 1 - _part((clock.value - end) / .12),
          child: Row(
            children: [
              SupportPicture(size: 124 / 3, ai: ai, writing: ai),
              const SizedBox(width: 8),
              Container(
                key: const ValueKey('support-typing'),
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 46 / 3),
                decoration: BoxDecoration(
                  color: SupportLook.theirs,
                  borderRadius: SupportBubble.shape(mine: false),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 16 / 3),
                      _dot(i, still),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(int i, bool still) {
    final up = still ? 0.0 : math.max(0.0, math.sin(clock.value * 7 - i * .8));
    return Transform.translate(
      offset: Offset(0, -3 * up),
      child: SizedBox.square(
        dimension: 22 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Color.lerp(
              const Color(0xFFB6C2D0),
              const Color(0xFF8FA0B5),
              up,
            ),
          ),
        ),
      ),
    );
  }
}

/// What stands above the messages of a conversation that began on another
/// page: the page goes on, and nothing the rider saw goes away. The server
/// does not have it, so a chat opened later is without it.
class SupportOpening {
  const SupportOpening({required this.day, required this.top, this.chosen});

  /// Its date line is there already.
  final DateTime day;
  final List<Widget> top;

  /// His choice, a message of its own there: not said again in his first.
  final String? chosen;
}

/// One thing the rider can choose.
typedef SupportChoice = ({String code, String label});

/// A conversation before the server has it: Movera's welcome, the choices,
/// his choice, Movera's question, and only then the field.
class SupportStory extends StatefulWidget {
  const SupportStory({
    super.key,
    required this.name,
    this.ride,
    this.line,
    this.choices,
    this.chosen,
    this.onChoose,
    this.underChoices,
    this.instead,
    this.after = const [],
    this.ai,
    required this.foot,
  });

  /// The AI's name when it answers first; null: it does not, or the server
  /// has not said it yet.
  final String? ai;

  /// The start of the keys: `ride-help`, `support`.
  final String name;

  /// The ride, on the card.
  final SupportRideDetails? ride;

  /// The ride's own line where the [ride] is not known.
  final String? line;

  /// Null: nothing to choose, he writes at once.
  final List<SupportChoice>? choices;

  /// What it is about, once that is chosen.
  final String? chosen;

  /// Null: not now.
  final ValueChanged<String>? onChoose;
  final Widget? underChoices;

  /// Movera's words where the app cannot send: in place of the welcome and
  /// the question.
  final String? instead;

  /// Below it all (a message that was sent without a conversation).
  final List<Widget> after;

  /// The write bar; it comes at the end, and then stays.
  final Widget foot;

  @override
  State<SupportStory> createState() => SupportStoryState();
}

class SupportStoryState extends State<SupportStory>
    with TickerProviderStateMixin {
  static const _welcomeAt = .5;
  static const _choicesAt = 1.15;
  static const _fieldAt = 2.75;

  /// The welcome and the choices. With nothing to choose it stops where the
  /// choices would come.
  late final AnimationController _ask = supportClock(this, _choicesAt + .7);

  /// From his choice to the field.
  late final AnimationController _answer;
  late final AnimationController _rise;
  final _scroll = NewestMessageScroll()..opensAtEnd = false;

  /// The write field is there; it stays, also when his topic was closed.
  bool _field = false;
  bool get fieldOpen => _field;

  /// The choices, to know where the chosen one was when it was touched.
  final _choicesBox = GlobalKey();

  /// Null: it was chosen on the page before.
  Offset? _from;
  double _choicesHigh = 0;

  /// The phone's clock: these messages are the app's own.
  final DateTime _begun = ServerClock.now().toLocal();
  DateTime? _chosenAt;

  String? get _ai => widget.instead == null ? widget.ai : null;

  /// Who said the welcome. The server's word about the AI may come later:
  /// then the top bar changes, not words he has read.
  String? _speaker;
  bool _spoke = false;

  void _speak() {
    if (_spoke || _ask.value < _welcomeAt) return;
    _spoke = true;
    _speaker = _ai;
  }

  bool get _nothingToChoose => widget.choices == null || widget.instead != null;

  @override
  void initState() {
    super.initState();
    _answer = supportClock(this, _fieldAt)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _openField();
      });
    _rise = supportClock(this, .6);
    _ask.addListener(_speak);
    if (widget.chosen == null && !_nothingToChoose) {
      unawaited(_ask.forward().orCancel.catchError(_left));
      return;
    }
    unawaited(
      _ask
          .animateTo(_choicesAt)
          .orCancel
          .then((_) {
            if (!mounted) return;
            if (widget.chosen != null && widget.instead == null) {
              _goOn();
            } else if (_nothingToChoose) {
              _openField();
            }
          })
          .catchError(_left),
    );
  }

  /// He left the page while it moved.
  void _left(Object error) {}

  void _openField() {
    if (_field || !mounted) return;
    setState(() => _field = true);
    _scroll.followNewest = true;
    _rise.forward();
  }

  @override
  void didUpdateWidget(SupportStory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chosen == widget.chosen) return;
    if (widget.chosen != null) {
      if (_ask.value >= _choicesAt) _goOn();
    } else {
      // His topic is not offered any more: the choices are there again.
      _from = null;
      _answer.value = 0;
      _ask.forward();
    }
  }

  /// He touched [code]; [pill] is where.
  void _choose(String code, BuildContext pill) {
    final box = pill.findRenderObject()! as RenderBox;
    final all = _choicesBox.currentContext!.findRenderObject()! as RenderBox;
    _from =
        box.localToGlobal(Offset.zero, ancestor: all) +
        const Offset(0, SupportChoicePill.touch);
    _choicesHigh = all.size.height;
    widget.onChoose!(code);
  }

  void _goOn() {
    _chosenAt = ServerClock.now().toLocal();
    _scroll.followNewest = true;
    _answer.forward(from: 0);
  }

  @override
  void dispose() {
    _ask.dispose();
    _answer.dispose();
    _rise.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// All of it as it stands, for the conversation that goes on. [told]: the
  /// server has his choice too.
  SupportOpening opening({bool told = true}) => SupportOpening(
    day: _begun,
    top: _top(context, moving: false, told: told),
    chosen: widget.chosen,
  );

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return SupportChatPage(
      ai: _ai,
      foot: AnimatedBuilder(
        animation: _rise,
        child: widget.foot,
        builder: (context, child) => _field
            ? ClipRect(
                // Its shadow goes a little over it.
                clipper: const _Above(),
                child: _Room(
                  from: safe,
                  part: MediaQuery.disableAnimationsOf(context)
                      ? 1
                      : _spring(_rise.value / .6),
                  child: child,
                ),
              )
            : SizedBox(height: safe),
      ),
      child: SupportMessagesArea(
        controller: _scroll,
        children: [..._top(context, moving: true), ...widget.after],
      ),
    );
  }

  List<Widget> _top(
    BuildContext context, {
    required bool moving,
    bool told = false,
  }) {
    final l = context.l10n;
    final ask = moving ? _ask : null;
    final answer = moving ? _answer : null;
    final chosen = widget.chosen;
    final time = L10n.formatTime(_begun);
    final speaker = _spoke ? _speaker : _ai;
    return [
      if (widget.ride != null || (widget.line ?? chosen) != null)
        SupportRideCard(
          key: ValueKey('${widget.name}-ride'),
          ride: widget.ride,
          line: widget.line,
          topic: chosen,
          // It comes after his choice; chosen before, it is there.
          topicBuilder: !moving || _from == null
              ? null
              : (row) => SupportPop(
                  clock: answer,
                  at: .1,
                  length: .5,
                  scales: false,
                  grows: true,
                  child: row,
                ),
        ),
      SupportDateLine(_begun),
      SupportPop(
        clock: ask,
        at: _welcomeAt,
        child: SupportBubble(
          text:
              widget.instead ??
              switch (speaker) {
                final name? => l.supportAiWelcome(name),
                null => l.rideHelpWelcome,
              },
          mine: false,
          below: time,
        ),
      ),
      if (widget.instead == null) ...[
        if (moving)
          _middle(chosen)
        else if (chosen != null)
          _his(chosen, sent: told),
        if (chosen != null)
          SupportWritten(
            clock: answer,
            ai: _ai != null,
            dotsAt: .85,
            bubbleAt: 1.98,
            bubble: SupportBubble(
              text: speaker == null ? l.rideHelpTellUs : l.supportAiTellMe,
              mine: false,
              below: L10n.formatTime(_chosenAt ?? _begun),
            ),
          ),
      ],
    ];
  }

  Key get _chosenKey => ValueKey('${widget.name}-chosen');

  Widget _his(String chosen, {bool sent = false}) => Padding(
    padding: const EdgeInsets.only(top: SupportLook.gap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SupportChoicePill(key: _chosenKey, label: chosen, his: 1),
        SupportTimeLine(L10n.formatTime(_chosenAt ?? _begun), sent: sent),
      ],
    ),
  );

  /// The choices, or his choice on its way.
  Widget _middle(String? chosen) {
    if (chosen == null) {
      if (_nothingToChoose) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: SupportLook.gap),
        child: _choices(),
      );
    }
    final from = _from;
    if (from == null) {
      return SupportPop(
        clock: _answer,
        at: 0,
        origin: Alignment.bottomRight,
        grows: true,
        child: _his(chosen),
      );
    }
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _answer,
      builder: (context, _) {
        final t = _answer.value;
        final gone = _part((t - .1) / .25);
        return _Room(
          from: SupportLook.gap + _choicesHigh,
          part: still ? 1 : _glide(t / .6),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (gone < 1 && !still)
                Positioned(
                  top: SupportLook.gap,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: 1 - gone,
                        child: Transform.translate(
                          offset: Offset(0, gone * 4.7),
                          child: _choices(without: chosen),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: SupportLook.gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Travel(
                      from: from,
                      left: still ? 0 : 1 - _glide((t - .15) / .55),
                      child: SupportChoicePill(
                        key: _chosenKey,
                        label: chosen,
                        his: still ? 1 : _glide(t / .5),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: SupportPop(
                        clock: _answer,
                        at: still ? 0 : .6,
                        scales: false,
                        child: SupportTimeLine(
                          L10n.formatTime(_chosenAt ?? _begun),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// [without]: that one has left, its place is empty.
  Widget _choices({String? without}) {
    final all = widget.choices!;
    return Column(
      key: without == null ? _choicesBox : null,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Two and two, as in the approved picture; a long name wraps.
        for (var i = 0; i < all.length; i += 2)
          Wrap(
            spacing: 22 / 3,
            children: [
              for (final (at, choice) in all.indexed.skip(i).take(2))
                SupportPop(
                  clock: _ask,
                  at: _choicesAt + at * .1,
                  length: .4,
                  scales: false,
                  child: Visibility.maintain(
                    visible: choice.label != without,
                    child: _touch(choice),
                  ),
                ),
            ],
          ),
        if (without == null) ?widget.underChoices,
      ],
    );
  }

  Widget _touch(SupportChoice choice) {
    final choose = widget.onChoose;
    return MergeSemantics(
      key: ValueKey('${widget.name}-choice-${choice.code}'),
      child: Semantics(
        button: true,
        enabled: choose != null,
        child: Builder(
          builder: (pill) => InkWell(
            onTap: choose == null ? null : () => _choose(choice.code, pill),
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: SupportChoicePill.touch,
              ),
              child: SupportChoicePill(label: choice.label),
            ),
          ),
        ),
      ),
    );
  }
}

class _Above extends CustomClipper<Rect> {
  const _Above();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, -20, size.width, size.height);

  @override
  bool shouldReclip(_Above old) => false;
}

/// [child] on its way: [left] of the way back to [from] (measured in the
/// room it stands at the right of).
class _Travel extends SingleChildRenderObjectWidget {
  const _Travel({required this.from, required this.left, super.child});

  final Offset from;
  final double left;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTravel(from, left);

  @override
  void updateRenderObject(BuildContext context, _RenderTravel object) => object
    ..from = from
    ..left = left
    ..markNeedsLayout();
}

class _RenderTravel extends RenderShiftedBox {
  _RenderTravel(this.from, this.left) : super(null);

  Offset from;
  double left;

  @override
  void performLayout() {
    final child = this.child!
      ..layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(Size(constraints.maxWidth, child.size.height));
    final home = Offset(size.width - child.size.width, 0);
    (child.parentData! as BoxParentData).offset = home + (from - home) * left;
  }
}
