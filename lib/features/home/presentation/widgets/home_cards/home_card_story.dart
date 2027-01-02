import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_wide_card.dart';

/// HOME CARDS H4/H5/H9 + Fable F2/F3: 2+ cards as a story in the Plan ahead
/// slot. Bars above the card; [secondsPerCard] per card; the switch takes
/// [switchMs] ease-in-out (the old card fades and slides a little left, the
/// new one fades in from the right, never both texts at once); a very slow
/// picture zoom.
///
/// It only runs while seen: not with Home's tickers off (another tab, a
/// page over Home), not under a pushed route, not in the background, not
/// when the card is off screen or faded out. No auto-advance with reduce
/// motion or a screen reader (manual swipe and the adjustable action stay).
/// A finger on the card pauses it. A horizontal swipe on the card changes
/// only the card (it wins the gesture arena over the sheet's tab swipe); a
/// vertical drag is left to the sheet.
class HomeCardStory extends StatefulWidget {
  const HomeCardStory({
    super.key,
    required this.cards,
    required this.actionFor,
    this.secondsPerCard = 4,
    this.switchMs = 900,
    this.onPictureFailed,
  });

  final List<HomeCard> cards;
  final VoidCallback? Function(HomeCard card) actionFor;
  final int secondsPerCard;
  final int switchMs;
  final void Function(HomeCard card)? onPictureFailed;

  /// How often the story checks it is still seen while it waits.
  static const visibilityPoll = Duration(milliseconds: 250);

  @override
  State<HomeCardStory> createState() => HomeCardStoryState();
}

class HomeCardStoryState extends State<HomeCardStory>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.secondsPerCard),
  )..addStatusListener(_onStatus);

  int _index = 0;

  /// +1 when the last move went forward, -1 back (the slide's side).
  int _direction = 1;
  bool _touching = false;
  bool _foreground = true;
  Timer? _poll;

  /// The id of the card on show.
  String get currentId => widget.cards[_index].id;

  bool get _manualOnly {
    final media = MediaQuery.maybeOf(context);
    return (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _poll = Timer.periodic(HomeCardStory.visibilityPoll, (_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depends on the route's "current" and the tickers: a change rebuilds.
    ModalRoute.isCurrentOf(context);
    TickerMode.valuesOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(HomeCardStory oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.secondsPerCard != widget.secondsPerCard) {
      _progress.duration = Duration(seconds: widget.secondsPerCard);
    }
    if (old.cards.length != widget.cards.length ||
        _index >= widget.cards.length) {
      final id = old.cards[_index.clamp(0, old.cards.length - 1)].id;
      final keep = widget.cards.indexWhere((c) => c.id == id);
      _index = keep < 0 ? 0 : keep;
      _progress.value = 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _go(1);
  }

  void _go(int by) {
    if (!mounted || widget.cards.length < 2) return;
    setState(() {
      _direction = by >= 0 ? 1 : -1;
      _index = (_index + by) % widget.cards.length;
      if (_index < 0) _index += widget.cards.length;
    });
    _progress.value = 0;
    _sync();
  }

  /// The card is seen: on screen for the most part and not faded out,
  /// offstage or under a pushed route.
  bool _seen() {
    if (!mounted) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    if (ModalRoute.isCurrentOf(context) == false) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    for (RenderObject? n = box; n != null; n = n.parent) {
      if (n is RenderOffstage && n.offstage) return false;
      if (n is RenderOpacity && n.opacity < 0.5) return false;
      if (n is RenderAnimatedOpacity && n.opacity.value < 0.5) return false;
      if (n is RenderSliverOpacity && n.opacity < 0.5) return false;
    }
    final view = View.maybeOf(context);
    if (view == null) return false;
    final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final shown = rect.intersect(screen);
    if (shown.width <= 0 || shown.height <= 0) return false;
    return shown.height >= rect.height * 0.6;
  }

  void _sync() {
    if (!mounted) return;
    final run =
        widget.cards.length > 1 &&
        _foreground &&
        !_touching &&
        !_manualOnly &&
        _seen();
    if (run && !_progress.isAnimating) {
      _progress.forward();
    } else if (!run && _progress.isAnimating) {
      _progress.stop();
    }
  }

  void _down() {
    _touching = true;
    _sync();
  }

  void _up() {
    _touching = false;
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final manual = _manualOnly;
    final switchTime = manual
        ? Duration.zero
        : Duration(milliseconds: widget.switchMs);
    final card = widget.cards[_index];
    final count = widget.cards.length;
    return Semantics(
      container: true,
      value: '${_index + 1} / $count',
      increasedValue: '${(_index + 1) % count + 1} / $count',
      decreasedValue: '${(_index - 1 + count) % count + 1} / $count',
      onIncrease: () => _go(1),
      onDecrease: () => _go(-1),
      child: Listener(
        onPointerDown: (_) => _down(),
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Bars(
              count: count,
              index: _index,
              progress: _progress,
              manual: manual,
            ),
            const SizedBox(height: 6),
            Expanded(
              child: GestureDetector(
                // Only horizontal: the sheet keeps every vertical drag.
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -50) _go(1);
                  if (v > 50) _go(-1);
                },
                behavior: HitTestBehavior.opaque,
                child: ClipRect(
                  child: AnimatedSwitcher(
                    duration: switchTime,
                    switchInCurve: Curves.easeInOut,
                    switchOutCurve: Curves.easeInOut,
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, ?current],
                    ),
                    transitionBuilder: (child, animation) {
                      final incoming =
                          child.key == ValueKey('home-card-slide-${card.id}');
                      return _Switch(
                        animation: animation,
                        incoming: incoming,
                        direction: _direction,
                        child: child,
                      );
                    },
                    child: AnimatedBuilder(
                      key: ValueKey('home-card-slide-${card.id}'),
                      animation: _progress,
                      builder: (context, _) => HomeWideCard(
                        key: ValueKey('home-card-${card.id}'),
                        card: card,
                        onAction: widget.actionFor(card),
                        zoom: manual ? 0 : _progress.value,
                        onPictureFailed: widget.onPictureFailed == null
                            ? null
                            : () => widget.onPictureFailed!(card),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The switch: the old card fades out in the first half while sliding a
/// little to the side it leaves by; the new one fades in over the second
/// half from the other side. The texts never show at once.
class _Switch extends StatelessWidget {
  const _Switch({
    required this.animation,
    required this.incoming,
    required this.direction,
    required this.child,
  });

  final Animation<double> animation;
  final bool incoming;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // For the outgoing child the animation runs 1 -> 0.
    final fade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.5, 1, curve: Curves.easeInOut),
    );
    final side = incoming ? direction * 0.08 : -direction * 0.08;
    final slide = Tween<Offset>(
      begin: Offset(side, 0),
      end: Offset.zero,
    ).animate(animation);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: child),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.count,
    required this.index,
    required this.progress,
    required this.manual,
  });

  final int count;
  final int index;
  final Animation<double> progress;
  final bool manual;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        key: const ValueKey('home-card-bars'),
        height: 3,
        child: AnimatedBuilder(
          animation: progress,
          builder: (context, _) => Row(
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: ClipRRect(
                    key: const ValueKey('home-card-bar'),
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: i < index
                          ? 1
                          : i > index
                          ? 0
                          : (manual ? 1 : progress.value),
                      minHeight: 3,
                      backgroundColor: const Color(0xFFE2E6E9),
                      color: const Color(0xFF1D252C),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
