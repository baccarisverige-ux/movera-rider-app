import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/payments/domain/paid_in_car.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// One picture of the story, with its words.
class PayInCarSlide {
  const PayInCarSlide({
    required this.photo,
    required this.at,
    required this.title,
    required this.text,
  });

  final ImageProvider photo;

  /// Which part of the photo stays when it does not fit.
  final Alignment at;
  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) text;
}

/// The card's colours (decision of 2026-12-23: the black story,
/// pay-story/story-black-2.png).
const Color _card = Color(0xFF0D0E12);
const Color _titleInk = Colors.white;
const Color _textInk = Color(0xC7FFFFFF);
const Color _buttonFill = Colors.white;
const Color _buttonInk = Color(0xFF111111);
const Color _edge = Color(0x38FFFFFF);
const Color _behind = Color(0x9E14161A);

/// What the rider must know while the search runs: how a ride is paid in the
/// car, and to check the number plate (owner 2026-12-23, decisions 248 to 253;
/// his own picture owner-pay-in-car-popup-2026-12-23.png and pay-story/, all
/// sizes from there, in points for a screen of 402): a floating card
/// over the searching screen.
///
/// A very short story: bars at the top fill up, the [slides] follow each
/// other, and after the last one it goes by itself. "I understand" takes all of
/// it away at once; a tap on the right half goes on, on the left half back,
/// a finger held down stops the clock; a swipe or a tap outside closes it.
///
/// It holds nothing up: the search runs under it. [open] true shows it; the
/// screen sets it to false when something else must be seen.
class PayInCarNote extends StatefulWidget {
  const PayInCarNote({super.key, required this.open, required this.slides});

  final ValueNotifier<bool> open;
  final List<PayInCarSlide> slides;

  static const _pay = PayInCarSlide(
    photo: AssetImage('assets/images/pay_in_car_photo.webp'),
    at: Alignment.topCenter,
    title: _payTitle,
    text: _payText,
  );
  static const _plate = PayInCarSlide(
    photo: AssetImage('assets/images/searching/card_safety.jpg'),
    at: Alignment(-.46, 0),
    title: _plateTitle,
    text: _plateText,
  );

  static const _inApp = PayInCarSlide(
    photo: AssetImage('assets/images/pay_in_app_photo.webp'),
    at: Alignment.topCenter,
    title: _appTitle,
    text: _appText,
  );

  /// THE RULE, in this one place (owner 2026-12-23), for a ride just booked
  /// for now. All paid in the car: how, and the number plate. All paid in
  /// the app: nothing left to do, and the plate; never a word about paying
  /// in the car. Only the plate when neither is true: a part from Movera
  /// Wallet and the rest in the car, nothing to pay, or an unknown method.
  static List<PayInCarSlide> storyFor(
    String? method, {
    int walletMinor = 0,
    required int payMinor,
  }) {
    if (payMinor <= 0) return const [_plate];
    if (paidInCar(method, walletMinor: walletMinor)) {
      return const [_pay, _plate];
    }
    if (paidInApp(method) || walletMinor >= payMinor) {
      return const [_inApp, _plate];
    }
    return const [_plate];
  }

  static String _payTitle(AppLocalizations l10n) => l10n.payInCarInfoTitle;
  static String _payText(AppLocalizations l10n) => l10n.payInCarNoteBody;
  static String _appTitle(AppLocalizations l10n) => l10n.payInAppTitle;
  static String _appText(AppLocalizations l10n) => l10n.payInAppBody;
  static String _plateTitle(AppLocalizations l10n) => l10n.payInCarPlateTitle;
  static String _plateText(AppLocalizations l10n) => l10n.payInCarPlateBody;

  /// How long one picture stands ("very short", decision 253).
  static const Duration slideTime = Duration(seconds: 3);

  /// Reads the pictures beforehand, so the card never comes without them.
  static void prepare(BuildContext context, List<PayInCarSlide> slides) {
    for (final slide in slides) {
      precacheImage(slide.photo, context, onError: (_, _) {});
    }
  }

  @override
  State<PayInCarNote> createState() => _PayInCarNoteState();
}

class _PayInCarNoteState extends State<PayInCarNote>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  )..addStatusListener(_onIn);
  late final Animation<double> _shown = CurvedAnimation(
    parent: _in,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  /// The bar of the picture that stands now.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: PayInCarNote.slideTime,
  )..addStatusListener(_onClock);

  late bool _there = widget.open.value;
  bool _started = false;
  int _slide = 0;

  /// Reduce motion: nothing moves, and nothing goes by itself.
  bool _still = false;

  /// A screen reader is on: no clock of its own.
  bool _spoken = false;
  bool _away = false;
  bool _held = false;
  Duration? _pressedAt;

  /// Where a finger holds the card.
  double _drag = 0;
  bool _dragging = false;

  bool get _noClock => _still || _spoken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.open.addListener(_onOpen);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _spoken = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    if (_there && !_started) {
      _started = true;
      if (_still) {
        _in.value = 1;
      } else {
        _in.forward();
      }
    }
    _run();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away = state != AppLifecycleState.resumed;
    _run();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.open.removeListener(_onOpen);
    _in.dispose();
    _clock.dispose();
    super.dispose();
  }

  /// The clock runs only while the card stands and nobody holds it.
  void _run() {
    final runs =
        widget.open.value &&
        _in.isCompleted &&
        !_noClock &&
        !_away &&
        !_held &&
        !_dragging;
    if (!runs) {
      _clock.stop();
    } else if (!_clock.isAnimating && !_clock.isCompleted) {
      _clock.forward();
    }
  }

  void _onIn(AnimationStatus status) {
    if (status == AnimationStatus.completed) _run();
    if (status == AnimationStatus.dismissed && !widget.open.value && mounted) {
      setState(() => _there = false);
    }
  }

  void _onClock(AnimationStatus status) {
    if (status == AnimationStatus.completed) _next();
  }

  void _onOpen() {
    if (widget.open.value || !_there) return;
    _clock.stop();
    if (_still) {
      setState(() => _there = false);
      return;
    }
    // Rebuilt at once: what is below can be touched while the card goes.
    setState(() {});
    _in.reverse();
  }

  void _close() => widget.open.value = false;

  void _next() {
    if (_slide + 1 >= widget.slides.length) {
      _close();
    } else {
      _show(_slide + 1);
    }
  }

  void _show(int slide) {
    if (!widget.open.value) return;
    setState(() => _slide = slide);
    _clock.value = 0;
    _run();
  }

  void _onPointerDown(PointerDownEvent event) {
    _pressedAt = event.timeStamp;
    _held = true;
    _run();
  }

  void _onPointerUp(PointerEvent event) {
    _pressFor = event.timeStamp - (_pressedAt ?? event.timeStamp);
    _held = false;
    _run();
  }

  Duration _pressFor = Duration.zero;

  void _onTapUp(TapUpDetails details, double width) {
    // A finger that held the picture only lets it go on.
    if (_pressFor > const Duration(milliseconds: 350)) return;
    if (details.localPosition.dx < width / 2) {
      _show(math.max(0, _slide - 1));
    } else {
      _next();
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final fast = (details.primaryVelocity ?? 0).abs() > 500;
    if (fast || _drag.abs() > 90) {
      _close();
      return;
    }
    setState(() {
      _dragging = false;
      _drag = 0;
    });
    _run();
  }

  @override
  Widget build(BuildContext context) {
    if (!_there) return const SizedBox.shrink();
    final open = widget.open.value;
    return IgnorePointer(
      ignoring: !open,
      child: ExcludeSemantics(
        excluding: !open,
        child: BlockSemantics(
          blocking: open,
          child: PointerInterceptor(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('pay-in-car-note-outside'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: _close,
                    onVerticalDragEnd: (_) => _close(),
                    child: FadeTransition(
                      opacity: _shown,
                      child: const ColoredBox(color: _behind),
                    ),
                  ),
                ),
                Positioned.fill(child: _place(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _place(BuildContext context) {
    return CustomSingleChildLayout(
      delegate: _NotePlace(MediaQuery.paddingOf(context)),
      child: FadeTransition(
        opacity: _shown,
        child: AnimatedBuilder(
          animation: _shown,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, 60 * (1 - _shown.value)),
            child: Transform.scale(
              scale: .96 + .04 * _shown.value,
              child: child,
            ),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: _still ? 0 : _drag),
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            builder: (context, y, child) =>
                Transform.translate(offset: Offset(0, y), child: child),
            child: LayoutBuilder(
              builder: (context, box) => Listener(
                onPointerDown: _onPointerDown,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerUp,
                child: GestureDetector(
                  excludeFromSemantics: true,
                  onTapUp: (d) => _onTapUp(d, box.maxWidth),
                  onVerticalDragStart: (_) {
                    _dragging = true;
                    _run();
                  },
                  onVerticalDragUpdate: (d) =>
                      setState(() => _drag += d.primaryDelta ?? 0),
                  onVerticalDragEnd: _onDragEnd,
                  onVerticalDragCancel: () {
                    _dragging = false;
                    _run();
                  },
                  child: _cardView(context, box),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const BorderRadius _round = BorderRadius.all(Radius.circular(32));

  Widget _cardView(BuildContext context, BoxConstraints box) {
    // The photo is 353 x 430 in the picture, the card 640. On a small screen, and with
    // large text, it gives way before the words have to scroll.
    final whole = box.maxWidth * 430 / 353;
    final room = box.maxHeight - _wordsHeight(context, box.maxWidth);
    final photo = math.max(math.min(whole, 120.0), math.min(whole, room));
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.slides[_slide].title(context.l10n),
      child: DecoratedBox(
        key: const ValueKey('pay-in-car-note'),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: _round,
          boxShadow: [
            BoxShadow(
              color: const Color(0x80000000),
              blurRadius: 50,
              offset: const Offset(0, 22),
            ),
          ],
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: _round,
            border: Border.all(color: _edge),
          ),
          child: ClipRRect(
            borderRadius: _round,
            child: Material(
              type: MaterialType.transparency,
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(child: _pages(context, photo)),
                      _button(context),
                    ],
                  ),
                  Positioned(top: 16, left: 20, right: 20, child: _bars()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// All slides lie on each other, so the card keeps one size.
  Widget _pages(BuildContext context, double photo) => SingleChildScrollView(
    physics: const ClampingScrollPhysics(),
    child: Stack(
      children: [
        for (final (i, slide) in widget.slides.indexed)
          ExcludeSemantics(
            key: ValueKey('pay-in-car-note-slide-$i'),
            excluding: i != _slide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _fade(i, Curves.linear, Curves.linear, _photo(slide, photo)),
                // The old words are gone before the new ones come.
                _fade(
                  i,
                  const Interval(.5, 1),
                  const Interval(0, .5),
                  _words(context, slide),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _fade(int slide, Curve come, Curve go, Widget child) =>
      AnimatedOpacity(
        opacity: slide == _slide ? 1 : 0,
        curve: slide == _slide ? come : go,
        duration: _still ? Duration.zero : const Duration(milliseconds: 300),
        child: child,
      );

  Widget _bars() => ExcludeSemantics(
    child: Row(
      key: const ValueKey('pay-in-car-note-bars'),
      children: [
        for (var i = 0; i < widget.slides.length; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 3,
                child: ColoredBox(
                  color: const Color(0x59FFFFFF),
                  child: AnimatedBuilder(
                    animation: _clock,
                    builder: (context, _) => FractionallySizedBox(
                      key: ValueKey('pay-in-car-note-bar-$i'),
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: i < _slide || (i == _slide && _noClock)
                          ? 1
                          : i == _slide
                          ? _clock.value
                          : 0,
                      child: const ColoredBox(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _photo(PayInCarSlide slide, double height) => SizedBox(
    height: height,
    child: ExcludeSemantics(
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        // It goes softly into the card.
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [.58, 1],
            colors: [Color(0x000D0E12), _card],
          ),
        ),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          // The bars can be seen on every photo.
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .186],
              colors: [Color(0x80000000), Color(0x00000000)],
            ),
          ),
          child: Image(
            image: slide.photo,
            fit: BoxFit.cover,
            alignment: slide.at,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );

  static final TextStyle _titleStyle = moveraFont(
    fontSize: 29,
    fontWeight: FontWeight.w700,
    color: _titleInk,
    height: 35 / 29,
    letterSpacing: -.6,
  );
  static final TextStyle _textStyle = moveraFont(
    fontSize: 16.5,
    color: _textInk,
    height: 24 / 16.5,
    letterSpacing: 0,
  );
  static final TextStyle _buttonStyle = moveraFont(
    fontSize: 16.5,
    fontWeight: FontWeight.w600,
    color: _buttonInk,
  );

  /// Large text: a long word needs the card's width.
  static double _side(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.6 ? 14 : 32;

  /// The smallest width at which [text] takes no more lines.
  double _balanced(BuildContext context, String text, double width) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(_textStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final tall = painter.height;
    // Never narrower than the longest word.
    var low = math.min(width, painter.minIntrinsicWidth);
    var high = width;
    while (high - low > 1) {
      final middle = (low + high) / 2;
      painter.layout(maxWidth: middle);
      if (painter.height > tall) {
        low = middle;
      } else {
        high = middle;
      }
    }
    painter.dispose();
    return math.min(width, high.ceilToDouble());
  }

  /// What stands under the photo: the longest words and the button.
  double _wordsHeight(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    double tall(String text, TextStyle style, double side, TextScaler scaler) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(style),
        ),
        textAlign: TextAlign.center,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: math.max(1, width - 2 * side));
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var words = 0.0;
    for (final slide in widget.slides) {
      final title = tall(slide.title(context.l10n), _titleStyle, 14, scaler);
      final text = tall(
        slide.text(context.l10n),
        _textStyle,
        _side(context),
        scaler,
      );
      words = math.max(words, 7 + title + 13 + text + 13);
    }
    final button = tall(
      context.l10n.payInCarNoteOk,
      _buttonStyle,
      43,
      scaler.clamp(maxScaleFactor: 2),
    );
    return words + 43 + math.max(51, button + 16);
  }

  Widget _words(BuildContext context, PayInCarSlide slide) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 7, 14, 13),
        child: Text(
          slide.title(context.l10n),
          textAlign: TextAlign.center,
          style: _titleStyle,
        ),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: _side(context)),
        child: Semantics(
          liveRegion: true,
          child: LayoutBuilder(
            builder: (context, box) => Center(
              child: SizedBox(
                width: _balanced(
                  context,
                  slide.text(context.l10n),
                  box.maxWidth,
                ),
                child: Text(
                  slide.text(context.l10n),
                  textAlign: TextAlign.center,
                  style: _textStyle,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 13),
    ],
  );

  Widget _button(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(23, 20, 23, 23),
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 51),
        child: FilledButton(
          key: const ValueKey('pay-in-car-note-continue'),
          onPressed: _close,
          style: FilledButton.styleFrom(
            backgroundColor: _buttonFill,
            foregroundColor: _buttonInk,
            shape: const StadiumBorder(),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          ),
          child: Text(
            context.l10n.payInCarNoteOk,
            textAlign: TextAlign.center,
            style: _buttonStyle,
          ),
        ),
      ),
    ),
  );
}

/// Where the card stands: 24.5 from the sides, under Close and Safety Kit
/// (134 of 874 in the picture) and in the middle of a taller screen. On a
/// small phone it takes the room it needs and stands higher.
class _NotePlace extends SingleChildLayoutDelegate {
  const _NotePlace(this.padding);

  final EdgeInsets padding;

  /// The row with Close and Safety Kit: 8 + 48, and 16 free.
  static const double _underButtons = 72;
  static const double _room = 12;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(
    maxWidth: math.min(400, box.maxWidth - 49),
    maxHeight: box.maxHeight - padding.vertical - 2 * _room,
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final wished = math.max(
      padding.top + _underButtons,
      (size.height - child.height) / 2,
    );
    final lowest = size.height - padding.bottom - _room - child.height;
    return Offset((size.width - child.width) / 2, math.min(wished, lowest));
  }

  @override
  bool shouldRelayout(_NotePlace old) => old.padding != padding;
}
