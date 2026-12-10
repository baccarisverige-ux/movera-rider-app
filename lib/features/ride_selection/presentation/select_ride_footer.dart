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
          _paymentButton(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Material(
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
                      // CHOOSE-RIDE-REDESIGN 6: the text follows the ride
                      // (at once: the button never reads grey).
                      child: Center(
                        child: _FadeOnChange(
                          fadeKey: selected?.id ?? '',
                          child: Text(
                            key: ValueKey(
                              'select-ride-book-text-${selected?.id ?? ''}',
                            ),
                            selected == null
                                ? context.l10n.noRidesAvailable
                                : _selection.bookingMode.ctaLabel(
                                    rideNameFor(selected.name),
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // Exact-v2 mockup: 19 pt Medium.
                            style: _v38RowText(
                              19,
                              weight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    key: const ValueKey('select-ride-book-later'),
                    borderRadius: BorderRadius.circular(7),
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
              ),
            ],
          ),
        ],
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
