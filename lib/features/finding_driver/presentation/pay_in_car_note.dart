import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/payments/domain/paid_in_car.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// One picture of the story, with its words.
class PayInCarSlide {
  const PayInCarSlide({
    required this.picture,
    required this.title,
    required this.text,
  });

  final RiderPicture picture;
  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) text;
}

/// The colours of the big card (owner approved 2026-12-24).
const Color _textInk = Color(0xFF55585F);
const Color _dot = Color(0xFFDDE1E8);
const Color _behind = Color(0x99000000);

/// What the rider must know while the search runs: how a ride is paid in the
/// car, and to check the number plate (owner 2026-12-23, decisions 248 to 253;
/// the look of 2026-12-24, rider-account/big1 and big2, all sizes from there,
/// in points for a screen of 402): a card at the foot of the searching
/// screen.
///
/// The [slides] follow each other by themselves, round and round, until the
/// rider taps "I understand": only that closes it (owner 2026-12-24). A tap
/// on the right half goes on, on the left half back, a finger held down stops
/// the clock.
///
/// It holds nothing up: the search runs under it. [open] true shows it; the
/// screen sets it to false when something else must be seen.
class PayInCarNote extends StatefulWidget {
  const PayInCarNote({super.key, required this.open, required this.slides});

  final ValueNotifier<bool> open;
  final List<PayInCarSlide> slides;

  static const _pay = PayInCarSlide(
    picture: RiderPicture.bigPayInTheCar,
    title: _payTitle,
    text: _payText,
  );
  static const _plate = PayInCarSlide(
    picture: RiderPicture.bigCheckThePlate,
    title: _plateTitle,
    text: _plateText,
  );

  static const _inApp = PayInCarSlide(
    picture: RiderPicture.bigAllSet,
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
      final loader = SvgAssetLoader(slide.picture.asset);
      svg.cache
          .putIfAbsent(
            loader.cacheKey(context),
            () => loader.loadBytes(context),
          )
          .ignore();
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

  /// Where the row of pictures stands: 0 = the first one.
  late final AnimationController _move = AnimationController.unbounded(
    vsync: this,
  );
  static const _moveTime = Duration(milliseconds: 550);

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
    _move.dispose();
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
        widget.slides.length > 1;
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

  /// After the last one the first comes again (owner 2026-12-24: it closes
  /// only with "I understand").
  void _next() => _show((_slide + 1) % widget.slides.length);

  void _show(int slide) {
    if (!widget.open.value) return;
    if (slide != _slide) {
      setState(() => _slide = slide);
      if (_still) {
        _move.value = slide.toDouble();
      } else {
        _move.animateTo(
          slide.toDouble(),
          duration: _moveTime,
          curve: Curves.easeInOutCubic,
        );
      }
    }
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
                  // Takes the touches, and does nothing with them.
                  child: FadeTransition(
                    key: const ValueKey('pay-in-car-note-outside'),
                    opacity: _shown,
                    child: const ColoredBox(color: _behind),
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
      // It comes up from the foot of the screen.
      child: AnimatedBuilder(
        animation: _shown,
        builder: (context, child) => FractionalTranslation(
          translation: Offset(0, 1 - _shown.value),
          child: child,
        ),
        child: LayoutBuilder(
          builder: (context, box) => Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapUp: (d) => _onTapUp(d, box.maxWidth),
              child: _cardView(context, box),
            ),
          ),
        ),
      ),
    );
  }

  static const BorderRadius _round = BorderRadius.vertical(
    top: Radius.circular(22 / 3),
  );

  /// From the card's edge to the picture, at the sides and above.
  static const double _around = 16;

  /// From the words to the button: the dots and the air round them.
  static const double _dotsHeight = 142 / 3;

  Widget _cardView(BuildContext context, BoxConstraints box) {
    // The picture is 370 x 275. On a small screen, and with large text, it
    // gives way before the words have to scroll.
    final whole =
        (box.maxWidth - 2 * _around) / RiderPicture.bigPayInTheCar.aspectRatio;
    final room = box.maxHeight - _wordsHeight(context, box.maxWidth);
    final photo = math.max(math.min(whole, 120.0), math.min(whole, room));
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.slides[_slide].title(context.l10n),
      child: DecoratedBox(
        key: const ValueKey('pay-in-car-note'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: _round,
          boxShadow: [
            BoxShadow(
              color: Color(0x4D000000),
              blurRadius: 40 / 3,
              offset: Offset(0, -10 / 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: _round,
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(child: _pages(context, photo)),
                SizedBox(
                  height: _dotsHeight,
                  child: widget.slides.length > 1 ? _bars() : null,
                ),
                _button(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The pictures stand in a row that moves; the words lie on each other, so
  /// the card keeps one size.
  Widget _pages(BuildContext context, double photo) => SingleChildScrollView(
    physics: const ClampingScrollPhysics(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(_around, _around, _around, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(44 / 3),
            child: SizedBox(height: photo, child: _pictures()),
          ),
        ),
        const SizedBox(height: 40 / 3),
        Stack(
          children: [
            for (final (i, slide) in widget.slides.indexed)
              SizedBox(
                key: ValueKey('pay-in-car-note-slide-$i'),
                width: double.infinity,
                child: ExcludeSemantics(
                  excluding: i != _slide,
                  child: AnimatedBuilder(
                    animation: _move,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(20 * (i - _move.value), 0),
                      child: child,
                    ),
                    // The old words are gone before the new ones come.
                    child: _fade(
                      i,
                      const Interval(.5, 1),
                      const Interval(0, .5),
                      _words(context, slide),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _pictures() => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _move,
      builder: (context, child) => Stack(
        children: [
          for (final (i, slide) in widget.slides.indexed)
            Positioned.fill(
              child: FractionalTranslation(
                translation: Offset(i - _move.value, 0),
                child: SvgPicture.asset(
                  slide.picture.asset,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _fade(int slide, Curve come, Curve go, Widget child) =>
      AnimatedOpacity(
        opacity: slide == _slide ? 1 : 0,
        curve: slide == _slide ? come : go,
        duration: _still ? Duration.zero : _moveTime,
        child: child,
      );

  /// A long one for the picture that stands, filling up with its time.
  Widget _bars() => ExcludeSemantics(
    child: Align(
      alignment: const Alignment(0, -.03),
      child: AnimatedBuilder(
        animation: Listenable.merge([_clock, _move]),
        builder: (context, _) => Row(
          key: const ValueKey('pay-in-car-note-bars'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.slides.length; i++) ...[
              if (i > 0) const SizedBox(width: 16 / 3),
              ClipRRect(
                borderRadius: BorderRadius.circular(8 / 3),
                child: SizedBox(
                  height: 16 / 3,
                  width:
                      16 / 3 +
                      64 / 3 * (1 - (i - _move.value).abs()).clamp(0, 1),
                  child: ColoredBox(
                    color: _dot,
                    child: FractionallySizedBox(
                      key: ValueKey('pay-in-car-note-bar-$i'),
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: i != _slide
                          ? 0
                          : _noClock
                          ? 1
                          : _clock.value,
                      child: const ColoredBox(color: RiderLook.ink),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  static final TextStyle _titleStyle = moveraFont(
    fontSize: 76 / 3,
    fontWeight: FontWeight.w600,
    color: RiderLook.ink,
    height: 92 / 76,
    letterSpacing: -.6,
  );
  static final TextStyle _textStyle = moveraFont(
    fontSize: 46 / 3,
    color: _textInk,
    height: 66 / 46,
    letterSpacing: 0,
  );
  static final TextStyle _buttonStyle = moveraFont(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: Colors.white,
    letterSpacing: -.25,
  );

  /// The black round main button (owner 2026-12-24, clean look). It stands
  /// in the room the full bar had ([_foot] high), so the card keeps its size.
  static const double _foot = 72;
  static const double _buttonHeight = 164 / 3;
  static const double _under = _foot - _buttonHeight;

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
      words = math.max(words, title + 4 + text);
    }
    final button = tall(
      context.l10n.payInCarNoteOk,
      _buttonStyle,
      40,
      scaler.clamp(maxScaleFactor: 2),
    );
    return _around +
        40 / 3 +
        words +
        _dotsHeight +
        math.max(_foot, button + 16 + _under) +
        _underWords(context);
  }

  /// The room for the phone's own bar under the button.
  static double _underWords(BuildContext context) =>
      math.max(0, MediaQuery.paddingOf(context).bottom - 62 / 3);

  Widget _words(BuildContext context, PayInCarSlide slide) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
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
    ],
  );

  Widget _button(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 2,
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, _under + _underWords(context)),
      child: FilledButton(
        key: const ValueKey('pay-in-car-note-continue'),
        onPressed: _close,
        style: riderRoundButtonStyle(height: _buttonHeight).copyWith(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          ),
        ),
        child: Text(
          context.l10n.payInCarNoteOk,
          textAlign: TextAlign.center,
          style: _buttonStyle,
        ),
      ),
    ),
  );
}

/// Where the card stands: at the foot of the screen, from side to side (in
/// the middle of a wide one), never under the status bar.
class _NotePlace extends SingleChildLayoutDelegate {
  const _NotePlace(this.padding);

  final EdgeInsets padding;

  static const double _room = 12;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(
    minWidth: math.min(500, box.maxWidth),
    maxWidth: math.min(500, box.maxWidth),
    maxHeight: box.maxHeight - padding.top - _room,
  );

  @override
  Offset getPositionForChild(Size size, Size child) =>
      Offset((size.width - child.width) / 2, size.height - child.height);

  @override
  bool shouldRelayout(_NotePlace old) => old.padding != padding;
}
