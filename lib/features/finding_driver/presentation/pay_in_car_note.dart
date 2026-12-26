import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_card_film.dart'
    deferred as film;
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
///
/// The drawings of the pay and the plate picture move (owner 2026-12-26,
/// big-cards-moving-5.mp4), the card itself does not change by it. The pay
/// picture shows cash the first time it comes, the phone the next, and so on
/// in turns. "You're all set" stands still.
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

  /// How long a drawing plays, in seconds: while its picture stands and
  /// while it goes.
  static const double filmTime = 3.55;

  /// The moving drawings, once they are read.
  static Map<RiderPicture, Widget Function(Animation<double>, bool)>? _films;
  static Future<void>? _reading;

  /// Reads the moving drawings. Called when the rider goes to set the pickup:
  /// after the booking it would be too late for the first card.
  static Future<void> readDrawings(BuildContext context) {
    final bundle = DefaultAssetBundle.of(context);
    return _reading ??= () async {
      try {
        await film.loadLibrary();
        _films = await film.load(bundle);
      } on Object {
        // The still pictures stay; the next card tries again.
        _reading = null;
      }
    }();
  }

  @visibleForTesting
  static bool get drawingsRead => _films != null;

  @visibleForTesting
  static void forgetDrawings() => _films = _reading = null;

  /// Reads the pictures beforehand, so the card never comes without them.
  static Future<void> prepare(
    BuildContext context,
    List<PayInCarSlide> slides,
  ) {
    for (final slide in slides) {
      final loader = SvgAssetLoader(slide.picture.asset);
      svg.cache
          .putIfAbsent(
            loader.cacheKey(context),
            () => loader.loadBytes(context),
          )
          .ignore();
    }
    return readDrawings(context);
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
  )..addStatusListener((_) => _run());
  static const _moveTime = Duration(milliseconds: 550);

  /// How far each picture's drawing has played, in seconds.
  late final List<AnimationController> _drawing = [
    for (final _ in widget.slides)
      AnimationController(
        vsync: this,
        upperBound: PayInCarNote.filmTime,
        duration: const Duration(milliseconds: 3550),
      ),
  ];

  /// The pictures that move. One that was not read in time stands still until
  /// it comes the next time: a drawing never changes while it is looked at.
  late final List<bool> _moving = [for (final _ in widget.slides) false];

  /// The pay picture's turn: cash, then the phone, then cash again.
  bool _cash = false;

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

  /// The picture of [slide] comes: moving, when its drawing was read.
  void _comes(int slide) {
    final picture = widget.slides[slide].picture;
    _moving[slide] = PayInCarNote._films?.containsKey(picture) ?? false;
    if (_moving[slide] && picture == RiderPicture.bigPayInTheCar) {
      _cash = !_cash;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      for (var i = 0; i < _moving.length; i++) {
        _comes(i);
      }
      if (PayInCarNote._films == null) {
        unawaited(PayInCarNote.readDrawings(context));
      }
    }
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
    for (final drawing in _drawing) {
      drawing.dispose();
    }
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
    // The drawings that are seen: the picture that stands, and the one that
    // goes. They also stop under a finger, in the background and for good
    // when the card is gone.
    final plays =
        _there && !_still && !_away && !_held && _in.value > 0 && _landed;
    for (final (i, drawing) in _drawing.indexed) {
      if (!plays || !_moving[i] || !(i == _slide || _move.isAnimating)) {
        drawing.stop();
      } else if (!drawing.isAnimating && !drawing.isCompleted) {
        drawing.forward();
      }
    }
  }

  /// The card has come up (and may be going again).
  bool _landed = false;

  void _onIn(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _landed = true;
      _run();
    }
    if (status == AnimationStatus.dismissed && !widget.open.value && mounted) {
      setState(() => _there = false);
      _run();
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
    _drawing[slide].value = 0;
    if (slide != _slide) {
      setState(() {
        _slide = slide;
        _comes(slide);
      });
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

  Widget _pictures() {
    final pictures = [
      for (final (i, slide) in widget.slides.indexed) _picture(i, slide),
    ];
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _move,
        builder: (context, child) => Stack(
          children: [
            for (final (i, picture) in pictures.indexed)
              Positioned.fill(
                child: FractionalTranslation(
                  translation: Offset(i - _move.value, 0),
                  child: picture,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A moving one paints alone, frame by frame: nothing is built for it and
  /// nothing round it or under it is painted again.
  Widget _picture(int i, PayInCarSlide slide) {
    if (_moving[i] && !_still) {
      return RepaintBoundary(
        child: PayInCarNote._films![slide.picture]!(_drawing[i], _cash),
      );
    }
    return SvgPicture.asset(
      slide.picture.asset,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
  }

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

  /// The app's own small card and cash, as big as in the film.
  static const Size _markSize = Size(61 / 3, 44 / 3);

  /// From the mark to its word.
  static const double _markGap = 3;

  /// The sticker's own square; its drawing fills 160 x 116 of 176.
  static const double _markWhole = 44 / 3 * 176 / 116;

  /// In "with card, phone or cash." the small card and cash stand just before
  /// their words (owner 2026-12-26: "beside the text"), in every language
  /// before its own.
  static final _marked = {
    RiderSticker.card: RegExp('(?<= )(card|kort|carte)[,.]?(?= |\$)'),
    RiderSticker.cash: RegExp('(?<= )(cash|kontanter|espèces)[,.]?(?= |\$)'),
  };

  /// The words of [slide]. A mark and its word are one piece: a line never
  /// ends between them.
  static List<InlineSpan> _line(BuildContext context, PayInCarSlide slide) {
    final text = slide.text(context.l10n);
    final line = <InlineSpan>[];
    var from = 0;
    if (slide.picture == RiderPicture.bigPayInTheCar) {
      for (final MapEntry(key: sticker, value: words) in _marked.entries) {
        final word = words.firstMatch(text);
        if (word == null || word.start < from) continue;
        line
          ..add(TextSpan(text: text.substring(from, word.start)))
          ..add(_MarkedWord(sticker, word[0]!));
        from = word.end;
      }
    }
    return line..add(TextSpan(text: text.substring(from)));
  }

  /// A painter for [_line], to measure it.
  TextPainter _measure(BuildContext context, PayInCarSlide slide) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = DefaultTextStyle.of(context).style.merge(_textStyle);
    final line = _line(context, slide);
    // A marked word grows with the text.
    final grow = scaler.scale(style.fontSize!) / style.fontSize!;
    final direction = Directionality.of(context);
    PlaceholderDimensions room(_MarkedWord marked) {
      final word = TextPainter(
        text: TextSpan(text: marked.word, style: style),
        textDirection: direction,
      )..layout();
      final room = PlaceholderDimensions(
        size: Size(_markSize.width + _markGap + word.width, word.height) * grow,
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        baselineOffset:
            word.computeDistanceToActualBaseline(TextBaseline.alphabetic) *
            grow,
      );
      word.dispose();
      return room;
    }

    return TextPainter(
      text: TextSpan(style: style, children: line),
      textAlign: TextAlign.center,
      textDirection: direction,
      textScaler: scaler,
    )..setPlaceholderDimensions([
      for (final marked in line.whereType<_MarkedWord>()) room(marked),
    ]);
  }

  /// The smallest width at which the words take no more lines.
  double _balanced(BuildContext context, PayInCarSlide slide, double width) {
    final painter = _measure(context, slide)..layout(maxWidth: width);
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
      final text = _measure(context, slide)
        ..layout(maxWidth: math.max(1, width - 2 * _side(context)));
      words = math.max(words, title + 4 + text.height);
      text.dispose();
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
                width: _balanced(context, slide, box.maxWidth),
                child: Text.rich(
                  TextSpan(children: _line(context, slide)),
                  // Read out as before, without the marks.
                  semanticsLabel: slide.text(context.l10n),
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

/// A word with its small sticker before it.
class _MarkedWord extends WidgetSpan {
  _MarkedWord(RiderSticker sticker, this.word)
    : super(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(
                left:
                    _PayInCarNoteState._markSize.width +
                    _PayInCarNoteState._markGap,
              ),
              child: Text(
                word,
                style: _PayInCarNoteState._textStyle,
                // The whole piece is made larger with the text.
                textScaler: TextScaler.noScaling,
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: SizedBox.fromSize(
                  key: ValueKey('pay-in-car-note-${sticker.name}'),
                  size: _PayInCarNoteState._markSize,
                  child: OverflowBox(
                    maxWidth: _PayInCarNoteState._markWhole,
                    maxHeight: _PayInCarNoteState._markWhole,
                    child: RiderStickerIcon(
                      sticker,
                      size: _PayInCarNoteState._markWhole,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  final String word;
}
