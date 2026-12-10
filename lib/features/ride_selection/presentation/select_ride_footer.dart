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
    // sits on the pay row: the footer's top line, shadow and the white
    // strip above the pay row fade out towards LOW (0) and are whole from
    // MIDDLE up (1). The footer keeps its height.
    return AnimatedBuilder(
      animation: _sheetSlide,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final mid = _midValue(media);
        final t = mid <= 0 ? 1.0 : (_sheetSlide.value / mid).clamp(0.0, 1.0);
        // Option A: Personal's own line above the pay row is the divider;
        // the footer's full-width line only goes with the Business card.
        final line = (_r5.business && AppScope.instance.flags.businessProfile)
            ? t
            : 0.0;
        return DecoratedBox(
          key: const ValueKey('select-ride-footer-top'),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: _SelectRideState._line.withValues(alpha: line),
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF162C36).withValues(alpha: 0.07 * t),
                blurRadius: 20,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColoredBox(
                color: Colors.white.withValues(alpha: t),
                child: const SizedBox(
                  width: double.infinity,
                  height: _v38FooterTopGap,
                ),
              ),
              child!,
            ],
          ),
        );
      },
      child: _footerBody(selected, bottomInset),
    );
  }

  Widget _footerBody(_RideOption? selected, double bottomInset) {
    return Container(
      width: double.infinity,
      // Exact-v2 mockup: (8 above with the line, drawn by [_footer]), 6
      // under the button.
      padding: EdgeInsets.fromLTRB(16, 0, 16, 6 + bottomInset),
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // LOW 12: the booking summary says the free change / cancel rule.
          if (_scheduledPickup != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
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
          // Owner 2026-12-10 (mockup "UNFOLD"): the pay row, the Select
          // button and the schedule square unfold once when the sheet first
          // shows (off unless [SelectRideEntryUnfold.enabled]).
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

  /// The pay row: first a small "● Personal" chip
  /// (from 0.25 s), which morphs (1.45-2.05 s) into the full row.
  Widget _unfoldPayRow(double s, bool animated) {
    final row = _paymentButton();
    if (!animated || s >= _EntryUnfold.length) return row;
    final appear = _unfoldPhase(s, 0.25, 0.5);
    final morph = Curves.easeInOutCubic.transform(_unfoldPhase(s, 1.45, 2.05));
    final rowIn = _unfoldPhase(s, 1.75, 2.05);
    final chipOut = 1 - _unfoldPhase(s, 1.45, 1.65);
    final business = _r5.business && AppScope.instance.flags.businessProfile;
    final chip = Padding(
      key: const ValueKey('select-ride-unfold-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: _v38Blue,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            business
                ? context.l10n.rideProfileBusiness
                : context.l10n.rideProfilePersonal,
            maxLines: 1,
            style: _v38RowText(14, weight: FontWeight.w500),
          ),
        ],
      ),
    );
    return Opacity(
      opacity: appear,
      child: Transform.translate(
        offset: Offset(0, 8 * (1 - Curves.easeOut.transform(appear))),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final widthStart = math.min(1.0, 124 / constraints.maxWidth);
            return ClipRRect(
              borderRadius: BorderRadius.circular(
                16 * (1 - morph) + 14 * morph,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _v38ScheduleFill.withValues(alpha: 1 - morph),
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: widthStart + (1 - widthStart) * morph,
                  heightFactor: 0.6 + 0.4 * morph,
                  child: Stack(
                    children: [
                      Opacity(opacity: rowIn, child: row),
                      Positioned.fill(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Opacity(opacity: chipOut, child: chip),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The Select button: rises 80 pt as a 55 % black pill, springs to full
  /// width, settles to radius 12; "Start your journey" then, at 2.3 s,
  /// "Select [ride]" with one light sheen.
  Widget _unfoldBook(_RideOption? selected, double s, bool animated) {
    final done = !animated || s >= _EntryUnfold.length;
    final label = selected == null
        ? context.l10n.noRidesAvailable
        : _selection.bookingMode.ctaLabel(rideNameFor(selected.name));
    final style = _v38RowText(19, weight: FontWeight.w500, color: Colors.white);
    final selectText = Text(
      key: ValueKey('select-ride-book-text-${selected?.id ?? ''}'),
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!animated) {
      return Material(
        // CHOOSE-RIDE-REDESIGN 6: pure black.
        color: _SelectRideState._cta,
        // Exact-v2 mockup: 55 tall, radius 7 (x 16..322).
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          key: const ValueKey('select-ride-book'),
          onTap: _bookingInFlight ? null : _book,
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            height: 55,
            // CHOOSE-RIDE-REDESIGN 6: the text follows the ride (at once:
            // the button never reads grey).
            child: Center(
              child: _FadeOnChange(
                fadeKey: selected?.id ?? '',
                child: selectText,
              ),
            ),
          ),
        ),
      );
    }
    const height = 55.0;
    final rise = Curves.easeOutCubic.transform(_unfoldPhase(s, 0, 0.45));
    final shown = _unfoldPhase(s, 0, 0.2);
    final widen = const _UnfoldSpring().transform(_unfoldPhase(s, 0.15, 0.7));
    final settle = Curves.easeInOut.transform(_unfoldPhase(s, 0.7, 1.0));
    final radius = height / 2 + (12 - height / 2) * settle;
    final startIn = _unfoldPhase(s, 0.45, 0.75);
    final out = Curves.easeIn.transform(_unfoldPhase(s, 2.3, 2.5));
    final swapIn = Curves.easeOutCubic.transform(_unfoldPhase(s, 2.42, 2.75));
    final sheen = _unfoldPhase(s, 2.45, 3.0);
    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(0, 80 * (1 - rise)),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final full = constraints.maxWidth;
            final width = full * (0.55 + 0.45 * widen);
            final shape = BorderRadius.circular(radius);
            return SizedBox(
              height: height,
              width: full,
              child: Center(
                child: OverflowBox(
                  maxWidth: full * 1.1,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Material(
                      color: _SelectRideState._cta,
                      borderRadius: shape,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey('select-ride-book'),
                        onTap: _bookingInFlight || !done ? null : _book,
                        child: ClipRRect(
                          borderRadius: shape,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // "Start your journey", up and out at 2.3 s.
                              if (out < 1)
                                Center(
                                  child: Opacity(
                                    opacity: startIn * (1 - out),
                                    child: Transform.translate(
                                      offset: Offset(0, -height * 0.8 * out),
                                      child: Text(
                                        context.l10n.rideStartJourney,
                                        key: const ValueKey(
                                          'select-ride-book-start',
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style,
                                      ),
                                    ),
                                  ),
                                ),
                              if (swapIn > 0)
                                Center(
                                  child: Opacity(
                                    opacity: swapIn,
                                    child: Transform.translate(
                                      offset: Offset(
                                        0,
                                        height * 0.8 * (1 - swapIn),
                                      ),
                                      child: selectText,
                                    ),
                                  ),
                                ),
                              if (sheen > 0 && sheen < 1)
                                IgnorePointer(
                                  child: CustomPaint(
                                    painter: _UnfoldSheen(sheen),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The schedule square pops in at 0.75 s (0.4 to 1, a slight overshoot).
  Widget _unfoldSchedule(double s, bool animated) {
    final square = _scheduleSquare(7);
    if (!animated || s >= _EntryUnfold.length) return square;
    final pop = _unfoldPhase(s, 0.75, 1.15);
    return Opacity(
      opacity: _unfoldPhase(s, 0.75, 0.9),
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
          child: SizedBox(
            width: 55,
            height: 55,
            child: Center(
              child: ExcludeSemantics(
                child: SvgPicture.asset(
                  'assets/icons/solar_calendar.svg',
                  key: const ValueKey('select-ride-book-later-icon'),
                  width: _v38ScheduleIcon,
                  height: _v38ScheduleIcon,
                  colorFilter: const ColorFilter.mode(
                    _SelectRideState._ink,
                    BlendMode.srcIn,
                  ),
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
/// ([fadeKey]); one text in the tree at a time. Owner (after TestFlight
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

/// Owner 2026-12-10 (mockup "UNFOLD", video for approval): the footer's
/// one-time entry animation. Off by default: the app and its tests show the
/// footer at once, as before.
class SelectRideEntryUnfold {
  SelectRideEntryUnfold._();

  /// Turns the entry animation on (the video turns it on).
  static bool enabled = false;
}

/// Where [s] (seconds) is between [from] and [to], from 0 to 1.
double _unfoldPhase(double s, double from, double to) =>
    ((s - from) / (to - from)).clamp(0.0, 1.0);

/// Plays the unfold once, the first time the footer shows; with the OS
/// "reduce motion" setting (or when off) everything shows at once.
class _EntryUnfold extends StatefulWidget {
  const _EntryUnfold({super.key, required this.builder});

  /// The whole unfold, in seconds.
  static const double length = 3.0;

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
    duration: const Duration(milliseconds: 3000),
  );
  final bool _animated = SelectRideEntryUnfold.enabled;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!_animated || MediaQuery.disableAnimationsOf(context)) {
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

/// One soft light band across the Select button.
class _UnfoldSheen extends CustomPainter {
  _UnfoldSheen(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const band = 70.0;
    final x = -band + (size.width + 2 * band) * progress;
    final rect = Rect.fromLTWH(x - band / 2, 0, band, size.height);
    canvas.save();
    canvas.translate(x, size.height / 2);
    canvas.skew(-0.35, 0);
    canvas.translate(-x, -size.height / 2);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_UnfoldSheen old) => old.progress != progress;
}
