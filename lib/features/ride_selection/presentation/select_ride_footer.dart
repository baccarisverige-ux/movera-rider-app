part of 'select_ride.dart';

extension _SelectRideFooter on _SelectRideState {
  /// The price the rider books at: the server quote when it is in, else
  /// the list price. Null in another currency than the zone's rules.
  Money? _bookingFare(_RideOption ride) {
    final quote = _selection.authoritativeQuotes[ride.id];
    final fare = quote != null
        ? Money(quote.totalMinor, quote.currency)
        : Money.fromLegacyMajor(ride.price, ride.currency);
    final zone = _zoneConfig;
    return zone == null || zone.currency == fare.currency ? fare : null;
  }

  /// The fixed bottom block: one thin payment line, then Book.
  Widget _footer(double bottomInset) {
    final selected = _selectedRideOrNull;
    // Owner (sheet_close_pins_selected_on_pay_line): at LOW the chosen card
    // sits on the pay row: the white strip above the pay row goes
    // away towards LOW (0) and is whole from MIDDLE up (1). The footer keeps its
    // height.
    // Owner 2026-12-23 (job-22-approved-white-line.png): the thin line with
    // its very light shadow is always there, painted over the white. At LOW
    // the card hangs over the footer's top, so the line stands under it.
    return AnimatedBuilder(
      animation: _sheetSlide,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final mid = _midValue(media);
        final t = mid <= 0 ? 1.0 : (_sheetSlide.value / mid).clamp(0.0, 1.0);
        final down = _payLineDown(media, t);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // White only from the line down: the chosen car's frame, which
            // stands on the line, is never under it.
            Positioned(
              left: 0,
              right: 0,
              top: down,
              bottom: 0,
              child: const ColoredBox(color: Colors.white),
            ),
            Column(
              key: const ValueKey('select-ride-footer-top'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: double.infinity,
                  height: _v38FooterTopGap,
                ),
                child!,
              ],
            ),
            Positioned(
              key: const ValueKey('select-ride-pay-line'),
              left: 0,
              right: 0,
              top: down - _v38PayLineShadow,
              child: const IgnorePointer(child: _PayLine()),
            ),
          ],
        );
      },
      child: _footerBody(selected, bottomInset),
    );
  }

  /// How far under the footer's top the payment line is: 0 from the middle
  /// stop up ([t] 1), at the low stop (0) under the chosen car's frame, which
  /// hangs over the footer's top. On a whole physical pixel, so it stays one
  /// sharp pixel.
  double _payLineDown(MediaQueryData media, double t) {
    final cardOver =
        _v38FooterTopGap - (_SelectRideState._handleHeight - _handleRow);
    final px = media.devicePixelRatio;
    return ((cardOver + _v38PayLineGap) * (1 - t) * px).roundToDouble() / px;
  }

  Widget _footerBody(_RideOption? selected, double bottomInset) {
    return Container(
      width: double.infinity,
      // Exact-v2 mockup: (8 above with the line, drawn by [_footer]), 6
      // under the button.
      padding: EdgeInsets.fromLTRB(16, 0, 16, 6 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // LOW 12: the booking summary says the free change / cancel rule.
          if (_scheduledPickup != null)
            Padding(
              // Room for the payment line, which stands lower at LOW
              // ([_footer]): it never runs through this text.
              padding: const EdgeInsets.only(
                top: _v38PayLineGap + 2,
                bottom: 4,
              ),
              child: Text(
                ReservationFormat.freeRule(
                  _zoneConfig?.freeChangeBeforeMin ??
                      RiderAppConfig.defaultFreeChangeBeforeMin,
                  // v0.18.49 Q10: the selected category's cancel rule.
                  rule: selected == null
                      ? null
                      : _zoneConfig?.reservationFeeFor(selected.id),
                  fare: selected == null ? null : _bookingFare(selected),
                ),
                key: const ValueKey<String>('select-ride-free-rule'),
                textAlign: TextAlign.center,
                style: _text(
                  11.5,
                  weight: FontWeight.w500,
                  color: _SelectRideState._muted,
                ),
              ),
            ),
          // Owner 2026-12-10 (UNFOLD final): the pay row, the Select
          // button and the schedule square unfold once when the sheet first
          // shows ([SelectRideEntryUnfold.enabled]).
          _EntryUnfold(
            key: const ValueKey('select-ride-entry-unfold'),
            builder: (context, s, animated) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _unfoldPayRow(s, animated),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _unfoldBook(selected, s, animated)),
                    const SizedBox(width: 8),
                    _unfoldSchedule(s, animated),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The pay row slides up and fades in, 80 ms after the button starts.
  Widget _unfoldPayRow(double s, bool animated) {
    final row = _paymentButton();
    if (!animated || s >= _EntryUnfold.length) return row;
    final t = Curves.easeOutCubic.transform(_unfoldPhase(s, 0.08, 0.38));
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: row),
    );
  }

  /// The Select button: "Select [ride]" from the start and tappable at
  /// once. On entry it rises 40 pt and springs from 70 % to full width while
  /// its corners go from pill to 12 (0.5 s). A press scales it to 0.97 with
  /// a light haptic. A new chosen ride rolls its name in (0.25 s).
  Widget _unfoldBook(_RideOption? selected, double s, bool animated) {
    final label = selected == null
        ? context.l10n.noRidesAvailable
        : _selection.bookingMode.ctaLabel(rideNameFor(selected.name));
    // Exact-v2 mockup: 19 pt Medium.
    final style = _v38RowText(19, weight: FontWeight.w500, color: Colors.white);
    // Large text (job C1): from text 1.6 (the app's large text) the label
    // is held at 2.0 inside the button and may take two lines; the button
    // grows to keep it whole. Below, the one-line 55 pt button as before
    // (the stored pictures at 1.3 stay).
    final scaler = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: _bookMaxTextScale);
    final large = scaler.scale(1) >= _bookLargeFrom;
    final text = Text(
      key: ValueKey('select-ride-book-text-${selected?.id ?? ''}'),
      label,
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      textAlign: large ? TextAlign.center : null,
      textScaler: large ? scaler : null,
      style: style,
    );
    // Owner 2026-12-10 (UNFOLD final): radius 12 (was 7) with the unfold.
    final endRadius = animated ? 12.0 : 7.0;
    final t = !animated || s >= _EntryUnfold.length ? 1.0 : s / 0.5;
    final phase = t.clamp(0.0, 1.0);
    final rise = Curves.easeOutCubic.transform(phase);
    final widen = const _UnfoldSpring().transform(phase);
    final roll = _RollOnChange(
      rollKey: selected?.id ?? '',
      enabled: animated,
      child: text,
    );
    final button = LayoutBuilder(
      builder: (context, constraints) {
        final full = constraints.maxWidth;
        final height = large
            ? _bookHeight(label, style, scaler, full - 2 * _bookLargePad)
            : 55.0;
        final radius =
            height / 2 +
            (endRadius - height / 2) * Curves.easeInOut.transform(phase);
        final shape = BorderRadius.circular(radius);
        return SizedBox(
          height: height,
          width: full,
          child: Center(
            child: OverflowBox(
              maxWidth: full * 1.1,
              child: SizedBox(
                width: full * (0.7 + 0.3 * widen),
                height: height,
                child: _PressScale(
                  // Owner 2026-12-10 (final): no press scale either; only
                  // the light haptic (kept behind [pressScale], Rule 21).
                  enabled: animated && SelectRideEntryUnfold.pressScale,
                  child: Material(
                    // CHOOSE-RIDE-REDESIGN 6: pure black.
                    color: _SelectRideState._cta,
                    borderRadius: shape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('select-ride-book'),
                      // Owner 2026-12-10: no splash, ripple or highlight;
                      // only the 0.97 press scale and the light haptic.
                      splashFactory: NoSplash.splashFactory,
                      highlightColor: Colors.transparent,
                      overlayColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      onTap: _bookingInFlight ? null : _book,
                      // The light haptic as the finger presses (with the
                      // 0.97 scale), not on release.
                      onTapDown: animated && !_bookingInFlight
                          ? (_) => HapticFeedback.lightImpact()
                          : null,
                      // CHOOSE-RIDE-REDESIGN 6: the text follows the ride.
                      child: Center(
                        child: large
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: _bookLargePad,
                                ),
                                child: roll,
                              )
                            : roll,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    if (phase >= 1) return button;
    return Opacity(
      opacity: _unfoldPhase(s, 0, 0.15),
      child: Transform.translate(
        offset: Offset(0, 40 * (1 - rise)),
        child: button,
      ),
    );
  }

  /// Large text (job C1): from this text scale the button may grow.
  static const _bookLargeFrom = 1.6;

  /// Large text (job C1): the button's label is never held under 2.0.
  static const _bookMaxTextScale = 2.0;

  /// Large text (job C1): room around the label when it may wrap.
  static const _bookLargePad = 12.0;

  /// Large text (job C1): the button's height for [label] in [width]: at
  /// least 55, else the label's two lines and [_bookLargePad] above and below.
  double _bookHeight(
    String label,
    TextStyle style,
    TextScaler scaler,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 2,
      textAlign: TextAlign.center,
    )..layout(maxWidth: math.max(0, width));
    final height = painter.height;
    painter.dispose();
    return math.max(55.0, height + 2 * _bookLargePad);
  }

  /// The schedule square pops in at 0.3 s (0.4 to 1, a slight overshoot);
  /// its radius stays 7.
  Widget _unfoldSchedule(double s, bool animated) {
    final square = _scheduleSquare(7);
    if (!animated || s >= _EntryUnfold.length) return square;
    final pop = _unfoldPhase(s, 0.3, 0.6);
    return Opacity(
      opacity: _unfoldPhase(s, 0.3, 0.4),
      child: Transform.scale(
        scale: 0.4 + 0.6 * Curves.easeOutBack.transform(pop),
        child: square,
      ),
    );
  }

  Widget _scheduleSquare(double radius) {
    return
    // UI-5: the icon-only button has a name for screen readers.
    Semantics(
      button: true,
      label: context.l10n.bookNowOrLater,
      // CHOOSE-RIDE-REDESIGN 6: a light grey SQUARE 54 x 54,
      // radius 18, the solar calendar at 29 pt in ink.
      child: Material(
        key: const ValueKey('select-ride-book-later-square'),
        color: _v38ScheduleFill,
        // Exact-v2 mockup: 55 x 55, radius 7 (x 330..386).
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          key: const ValueKey('select-ride-book-later'),
          borderRadius: BorderRadius.circular(radius),
          onTap: _showBookingPicker,
          child: const SizedBox(
            width: 55,
            height: 55,
            child: Center(
              child: ExcludeSemantics(
                child: LaterCalendarIcon(
                  key: ValueKey('select-ride-book-later-icon'),
                  size: _v38ScheduleIcon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The pay-in-car picture of the payment row (owner 2026-11-19, mock-up
  /// S2: banknote, card and phone with two arrows), straight on the white
  /// row. It takes the place of the 42 x 38 tile in the layout, so the row's
  /// height and its texts stay where they were; the picture itself is drawn
  /// 50 x 50 around that place. Like the icon before it, it says nothing to
  /// a screen reader: the row is still read by its two texts.
  Widget _payInCarPicture() {
    return const SizedBox(
      width: 42,
      height: 38,
      child: OverflowBox(
        minWidth: 36,
        maxWidth: 36,
        minHeight: 36,
        maxHeight: 36,
        // RIDER-CHOOSE-RIDE-V38: the owner's icon at 36 pt.
        child: Image(
          key: ValueKey('select-ride-pay-in-car-picture'),
          image: AssetImage(AppAssets.payInCarV38),
          width: 36,
          height: 36,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    );
  }

  Widget _brandMark(String brand) {
    Widget logo;
    Color background = Colors.white;
    final savedCard = _selection.savedCardFor(brand);
    if (savedCard != null) {
      logo = CardBrandLabel(savedCard.brand);
    } else if (brand == 'apple' || brand == 'cards') {
      // Owner rules: no other company's logo (Apple Pay is named as text).
      logo = const Icon(
        Icons.credit_card_rounded,
        color: Color(0xFF11181D),
        size: 22,
      );
    } else if (brand == 'cash') {
      background = const Color(0xFFEEF6F0);
      logo = const Icon(
        Icons.directions_car_filled_outlined,
        color: Color(0xFF1F7A4D),
        size: 20,
      );
    } else {
      logo = Image.asset(
        excludeFromSemantics: true,
        AppAssets.wallet,
        color: _SelectRideState._ink,
        fit: BoxFit.contain,
      );
    }
    return Container(
      width: 42,
      height: 38,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: background == Colors.white
              ? _SelectRideState._line
              : background,
        ),
      ),
      child: logo,
    );
  }
}

/// CHOOSE-RIDE-REDESIGN 6: the Select text follows the chosen ride
/// ([fadeKey]); one text in the tree at a time. Kept (Rule 21): replaced by
/// [_RollOnChange] (owner 2026-12-10).
// ignore: unused_element Owner (after TestFlight
/// 92): no fade any more, so the button never reads grey.
class _FadeOnChange extends StatefulWidget {
  const _FadeOnChange({required this.fadeKey, required this.child});

  final String fadeKey;
  final Widget child;

  static const Duration duration = Duration(milliseconds: 200);

  @override
  State<_FadeOnChange> createState() => _FadeOnChangeState();
}

class _FadeOnChangeState extends State<_FadeOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: _FadeOnChange.duration,
    value: 1,
  );

  @override
  void didUpdateWidget(_FadeOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fadeKey == widget.fadeKey) return;
    // Owner (after TestFlight 92): the button stays black with its text
    // fully shown while the chosen ride changes (a fade from nothing read
    // as a grey button): the new text shows at once.
    _fade.value = 1;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    key: const ValueKey('select-ride-book-fade'),
    opacity: _fade,
    child: widget.child,
  );
}

/// Owner 2026-12-10 (UNFOLD final, "Simple & classy"): the footer's entry
/// animation (once, under 1 s), the Select name roll and the press scale.
class SelectRideEntryUnfold {
  SelectRideEntryUnfold._();

  /// On (owner 2026-12-10). Off gives the footer as before (radius 7, no
  /// movement).
  static bool enabled = true;

  /// Owner 2026-12-10 (final): the opening entry is off (the footer is there
  /// at once and still); the name roll and the press stay ([enabled]).
  static bool playsOnOpen = false;

  /// Owner 2026-12-10 (final, "no animation on the buttons at all"): the
  /// 0.97 press scale on Select is off; the light haptic stays.
  static bool pressScale = false;
}

/// Where [s] (seconds) is between [from] and [to], from 0 to 1.
double _unfoldPhase(double s, double from, double to) =>
    ((s - from) / (to - from)).clamp(0.0, 1.0);

/// Plays the unfold once, the first time the footer shows; with the OS
/// "reduce motion" setting (or when off) everything shows at once.
class _EntryUnfold extends StatefulWidget {
  const _EntryUnfold({super.key, required this.builder});

  /// The whole unfold, in seconds.
  static const double length = 0.7;

  /// Builds the footer at [seconds] into the unfold; [animated] is false
  /// when the unfold is off (the footer as before).
  final Widget Function(BuildContext context, double seconds, bool animated)
  builder;

  @override
  State<_EntryUnfold> createState() => _EntryUnfoldState();
}

class _EntryUnfoldState extends State<_EntryUnfold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  final bool _animated = SelectRideEntryUnfold.enabled;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Owner 2026-12-10 (final): no opening animation. The Select button,
    // the pay row and the schedule square are there at once and still; the
    // name roll on a ride change and the press stay. The entry is kept
    // behind [SelectRideEntryUnfold.playsOnOpen] (Rule 21).
    if (!_animated ||
        !SelectRideEntryUnfold.playsOnOpen ||
        MediaQuery.disableAnimationsOf(context)) {
      _clock.value = 1;
    } else {
      _clock.forward();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _clock,
    builder: (context, _) =>
        widget.builder(context, _clock.value * _EntryUnfold.length, _animated),
  );
}

/// The Select button's widening: a spring that overshoots about 3 % and
/// settles exactly at 1.
class _UnfoldSpring extends Curve {
  const _UnfoldSpring();

  @override
  double transformInternal(double t) =>
      1 - math.exp(-8 * t) * math.cos(8 * t) * (1 - t);
}

/// Owner 2026-12-10: when the chosen ride changes, the Select name rolls:
/// the old text slides up and fades, the new one slides in from below
/// (0.25 s). Off, or with reduce motion, the new text shows at once.
class _RollOnChange extends StatefulWidget {
  const _RollOnChange({
    required this.rollKey,
    required this.enabled,
    required this.child,
  });

  final String rollKey;
  final bool enabled;
  final Widget child;

  static const Duration duration = Duration(milliseconds: 250);

  @override
  State<_RollOnChange> createState() => _RollOnChangeState();
}

class _RollOnChangeState extends State<_RollOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: _RollOnChange.duration,
    value: 1,
  );
  Widget? _old;

  @override
  void didUpdateWidget(_RollOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rollKey == widget.rollKey) return;
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      _old = null;
      _roll.value = 1;
      return;
    }
    _old = oldWidget.child;
    _roll.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _old = null);
    });
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: AnimatedBuilder(
      animation: _roll,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_roll.value);
        final old = _old;
        if (old == null || t >= 1) return widget.child;
        return Stack(
          alignment: Alignment.center,
          children: [
            FractionalTranslation(
              translation: Offset(0, -t),
              child: Opacity(opacity: 1 - t, child: old),
            ),
            FractionalTranslation(
              translation: Offset(0, 1 - t),
              child: Opacity(opacity: t, child: widget.child),
            ),
          ],
        );
      },
    ),
  );
}

/// Owner 2026-12-10: a press scales the Select button to 0.97, then back.
/// Off, or with reduce motion, no movement.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        key: const ValueKey('select-ride-book-press'),
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// The line over the payment part: one physical pixel, #DEDEE0, and a very
/// light shadow above it.
class _PayLine extends StatelessWidget {
  const _PayLine();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(
        width: double.infinity,
        height: _v38PayLineShadow,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x05000000)],
            ),
          ),
        ),
      ),
      ColoredBox(
        color: const Color(0xFFDEDEE0),
        child: SizedBox(
          width: double.infinity,
          height: 1 / MediaQuery.devicePixelRatioOf(context),
        ),
      ),
    ],
  );
}
