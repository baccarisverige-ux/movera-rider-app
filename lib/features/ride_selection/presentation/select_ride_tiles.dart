part of 'select_ride.dart';

extension _SelectRideTiles on _SelectRideState {
  /// The sheet's content. Built with the screen, not with the sheet's
  /// position: the parts that follow the position (the list fading in
  /// above the low stop, the descriptions growing in towards the full stop,
  /// the handle's label and the chosen ride shown at the low stop) each
  /// listen to [_sheetSlide] on their own, so a drag tick rebuilds no row.
  /// Owner (iPhone PWA): rebuilding every row, its fonts and its times on
  /// each tick of the drag was most of the frame
  /// (docs/select-ride-sheet-performance.md).
  Widget _sheetBody(MediaQueryData media, ScrollController scroll) {
    final mid = _midValue(media);
    // 0 at the low stop → 1 at the middle: the other rides come in.
    final listReveal = _sheetSlide.drive(_ListReveal(mid));
    // 0 at the middle → 1 at full: descriptions and badges.
    final detail = _sheetSlide.drive(_DetailReveal(mid));
    final selectedRide = _selectedRideOrNull;
    // Owner v38 (IMG_9651): no "Rides for you" / "Premium" headings.
    final entries = _listEntries.where((e) => e.ride != null).toList();
    final body = Column(
      children: [
        // Title, promotion and filters stay put while the rides scroll
        // under them; dragging here still moves the sheet.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (details) =>
              _onHeaderDragUpdate(details, media),
          onVerticalDragEnd: (details) => _onHeaderDragEnd(details, media),
          child: Column(
            children: [
              // Mockup v3: the handle row is 22 pt; its 44 pt touch area
              // (Fable B, option a) is the hit area laid over it below.
              SizedBox(
                width: double.infinity,
                height: _SelectRideState._handleHeight,
                child: Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _SelectRideState._line,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              // The screen's name stays a heading for screen readers only.
              Semantics(
                key: const ValueKey('select-ride-screen-heading'),
                container: true,
                header: true,
                label: context.l10n.chooseYourRide,
                child: const SizedBox(width: double.infinity, height: 0.01),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              FadeTransition(
                opacity: listReveal,
                child: ListView.builder(
                  key: const ValueKey('select-ride-list'),
                  controller: scroll,
                  padding: EdgeInsets.fromLTRB(
                    _v38Inset,
                    2,
                    _v38Inset,
                    _footerHeight(media) + 8,
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    return _rideTile(
                      entries[index].ride!,
                      detail: detail,
                      divider: _dividerAbove(entries, index),
                      // Owner v38 ("Same distance between cars except
                      // first"): every card after the first keeps a badge
                      // row's room at FULL, badge or not.
                      badgeSlot: index > 0,
                    );
                  },
                ),
              ),
              // At the low stop only the chosen ride shows.
              if (selectedRide != null)
                AnimatedBuilder(
                  animation: listReveal,
                  builder: (context, child) {
                    final reveal = listReveal.value;
                    return Positioned(
                      left: _v38Inset,
                      right: _v38Inset,
                      top: 2,
                      child: Offstage(
                        offstage: reveal >= 0.999,
                        child: IgnorePointer(
                          ignoring: reveal > 0.5,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: FadeTransition(
                    opacity: ReverseAnimation(listReveal),
                    // Owner round 3: a swipe on the chosen ride moves the
                    // sheet too.
                    child: GestureDetector(
                      key: const ValueKey('select-ride-low-row-drag'),
                      onVerticalDragUpdate: (d) =>
                          _onHeaderDragUpdate(d, media),
                      onVerticalDragEnd: (d) => _onHeaderDragEnd(d, media),
                      child: ColoredBox(
                        color: Colors.white,
                        // Owner v38 (mockup-middle-like-low-3stops): at LOW
                        // the card shows its description, no badge row.
                        child: _BarHeightProbe(
                          onHeight: _onLowCardHeight,
                          child: _rideTile(
                            selectedRide,
                            detail: const AlwaysStoppedAnimation<double>(0),
                            lowCard: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: body),
        // Fable B, option (a): the handle's 44 pt touch area, transparent,
        // over the 22 pt handle row and the first card's top padding; the
        // card's own tap works below it.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: _SelectRideState._handleTouch,
          child: AnimatedBuilder(
            animation: _sheetSlide,
            builder: (context, child) => Semantics(
              button: true,
              label: _sheetSlide.value > 0.98
                  ? context.l10n.showFewerRides
                  : context.l10n.showAllRides,
              child: child,
            ),
            child: GestureDetector(
              key: const ValueKey('select-ride-sheet-handle'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggleSheet(media),
              onVerticalDragUpdate: (details) =>
                  _onHeaderDragUpdate(details, media),
              onVerticalDragEnd: (details) => _onHeaderDragEnd(details, media),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        // Fable A: when the busy retries ran out (R1), "Try again" sits at
        // the right end of the handle row (44 pt to tap), above the handle
        // area; the sheet keeps its height.
        if (_selection.busyRetry.gaveUp)
          Positioned(
            top: 0,
            right: 8,
            height: 44,
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(height: 44, child: _busyRetryButton()),
            ),
          ),
      ],
    );
  }

  /// v38: a line above a plain row whose row above is a plain ride too.
  bool _dividerAbove(
    List<({String? heading, _RideOption? ride})> entries,
    int index,
  ) {
    if (index == 0) return false;
    final ride = entries[index].ride;
    final above = entries[index - 1].ride;
    final chosen = _selection.selectedRideId;
    return ride != null &&
        above != null &&
        ride.id != chosen &&
        above.id != chosen;
  }

  /// "30 % promotion applied ⓘ" in teal; tap for the details.
  // Kept (Rule 21): v38 shows the black promo band instead.
  // ignore: unused_element
  Widget _promotionLine(RiderPromotion promotion) {
    final line = Semantics(
      button: true,
      child: InkWell(
        key: const ValueKey('select-ride-promotion-line'),
        onTap: () => _openPromotionDetails(promotion),
        child: SizedBox(
          height: _SelectRideState._promotionLineHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.local_offer_rounded,
                  size: 17,
                  color: _SelectRideState._teal,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    context.l10n.promotionApplied('${promotion.percentOff}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(
                      15.5,
                      weight: FontWeight.w600,
                      color: _SelectRideState._tealText,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.info_outline_rounded,
                  size: 17,
                  color: _SelectRideState._tealText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!_selection.busyRetry.gaveUp) return line;
    // The promotion line keeps its place and its tap; "Try again" sits at
    // its end, outside its tap area.
    return SizedBox(
      height: _SelectRideState._promotionLineHeight,
      child: Row(
        children: [
          Expanded(child: line),
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 6),
            child: _busyRetryButton(),
          ),
        ],
      ),
    );
  }

  /// "Rides for you" / "Premium": shown once the sheet is fully up.
  // Kept (Rule 21): v38 has no headings on this sheet.
  // ignore: unused_element
  Widget _groupHeading(
    String text, {
    required Animation<double> detail,
    required bool first,
  }) {
    return _SelectRideState._reveal(
      detail,
      Padding(
        padding: EdgeInsets.fromLTRB(8, first ? 10 : 18, 8, 8),
        child: Semantics(
          header: true,
          child: Text(
            text,
            key: ValueKey('select-ride-heading-$text'),
            style: _text(19, weight: FontWeight.w700, letterSpacing: -0.3),
          ),
        ),
      ),
    );
  }

  /// Every category's price before and after the promotion, from the quotes
  /// we have right now; categories still waiting for a quote are left out.
  Map<String, PromotionPrice> _promotionPrices() {
    final prices = <String, PromotionPrice>{};
    for (final ride in _allRides) {
      final quote = _selection.authoritativeQuotes[ride.id];
      if (quote == null) continue;
      // PROMOTIONS wire: with the server's appliedDiscount the total is the
      // full price; without one these are the same numbers as before.
      prices[ride.id] = (
        original: Money(quote.fullMinor, quote.currency).major,
        discounted: Money(quote.payMinor, quote.currency).major,
      );
    }
    return prices;
  }

  /// The promo ticket opens the details with this screen's current prices.
  Future<void> _openPromotionDetails(RiderPromotion promotion) {
    return PromotionDetailsSheet.open(
      context,
      promotion,
      categories: [
        for (final ride in _allRides)
          PromotionCategory(id: ride.id, name: ride.name),
      ],
      prices: _promotionPrices(),
      currency: _selection.currency,
    );
  }

  /// The quote's discount for [ride], in kr (0 when none).
  double _discountFor(_RideOption ride) {
    final quote = _selection.authoritativeQuotes[ride.id];
    if (quote == null || quote.discountMinor <= 0) return 0;
    return Money(quote.discountMinor, quote.currency).major;
  }

  /// PROMOTIONS wire (contract 0.18.213 `Quote.appliedDiscount`): what the
  /// server's applied discount takes off [ride]'s quoted total, in kr. The
  /// total stays the full price and the row shows it crossed out next to
  /// what the rider pays. 0 without one, or while the row does not show
  /// the quote's own price (then the row is as before).
  double _appliedDiscountFor(_RideOption ride) {
    final quote = _selection.authoritativeQuotes[ride.id];
    if (quote == null || quote.appliedOffMinor <= 0) return 0;
    if (_selection.authoritativePriceFor(ride.id) == null) return 0;
    return Money(quote.appliedOffMinor, quote.currency).major;
  }

  /// RIDER-CHOOSE-RIDE-V38 step 2: one ride row. The chosen ride is a card
  /// (2 px green outline, radius 12, 16 pt from the screen edge, no
  /// shadow); the others are plain rows with a 1 px line from the text
  /// column ([divider]).
  Widget _rideTile(
    _RideOption ride, {
    required Animation<double> detail,
    bool divider = false,
    bool lowCard = false,
    bool badgeSlot = false,
  }) {
    final selected = ride.id == _selection.selectedRideId;
    final price = _priceFor(ride);
    final applied = _appliedDiscountFor(ride);
    // One discount per row: the server's applied discount when the quote
    // has one, else the quote's own discount line (as before).
    final discount = applied > 0 ? applied : _discountFor(ride);
    // rider-u191: the category that will be booked is announced.
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('select-ride-tile-${ride.id}'),
          onTap: () => _selectRide(ride.id),
          borderRadius: BorderRadius.circular(_v38Radius),
          child: Stack(
            children: [
              AnimatedContainer(
                key: ValueKey('select-ride-card-${ride.id}'),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minHeight: 48),
                padding: selected ? _v38ChosenPadding : _v38RowPadding,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(_v38Radius),
                  border: Border.all(
                    color: selected ? _v38Green : Colors.transparent,
                    width: _v38Border,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Owner round 2: the white car like the other ride
                    // apps, with what tells the type apart beside it.
                    RidePicture(
                      rideId: ride.id,
                      glyph: ride.glyphKey,
                      glyphIcon: ride.glyph,
                      imageKey: ride.image,
                    ),
                    const SizedBox(width: _v38PictureGap),
                    Expanded(
                      child: _rideTexts(
                        detail,
                        lowCard,
                        badgeSlot,
                        ride,
                        selected,
                        price,
                        discount,
                        applied,
                      ),
                    ),
                  ],
                ),
              ),
              if (divider)
                Positioned(
                  top: 0,
                  left: _v38TextLeft,
                  right: 10,
                  child: Container(
                    key: ValueKey('select-ride-divider-${ride.id}'),
                    height: 1,
                    color: _v38Divider,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The text column of a row: title + price, the meta line (+ the old
  /// price), the wallet / fee / debt lines, the sub-line and the tag.
  Widget _rideTexts(
    Animation<double> detail,
    bool lowCard,
    bool badgeSlot,
    _RideOption ride,
    bool selected,
    double price,
    double discount,
    double applied,
  ) {
    final titleStyle = _text(
      18,
      weight: FontWeight.w600,
      height: 23 / 18,
      letterSpacing: -0.2,
    );
    // PROMOTIONS wire: [price] is the quote's total. With the server's
    // applied discount ([applied] > 0) that is the full price and the
    // rider pays [pay]; without one [pay] is [price], as before.
    final pay = applied > 0 ? price - applied : price;
    final priceRoll = RidePriceRoll(
      key: ValueKey('select-ride-price-${ride.id}'),
      serverText: switch (_selection.authoritativePriceFor(ride.id)) {
        final double server => _kr(applied > 0 ? server - applied : server),
        null => null,
      },
      quoting: _selection.isQuoting(ride.id),
      stillQuoting: () => _selection.isQuoting(ride.id),
      failed: _selection.quoteFailed(ride.id),
      widthText: _kr(pay > 0 ? pay : 999),
      // Today's end state with no server price: no quote yet for
      // a pickup outside the list's currency: no price, not a
      // wrong one. A failed price: no loader (follow-up #641).
      fallbackText: _hasPrice(ride)
          ? _kr(pay)
          : _selection.quoteFailed(ride.id)
          ? ''
          : '…',
      style: titleStyle,
    );
    final oldPrice = Text(
      _kr(pay + discount),
      key: ValueKey('select-ride-old-price-${ride.id}'),
      style: _text(
        14,
        weight: FontWeight.w400,
        color: _v38Grey,
        height: 20 / 14,
      ).copyWith(decoration: TextDecoration.lineThrough),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                rideNameFor(ride.name),
                key: ValueKey('select-ride-title-${ride.id}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            ),
            const SizedBox(width: 6),
            if (discount > 0) ...[
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Icon(
                  Icons.local_offer_rounded,
                  size: 12,
                  color: _v38Green,
                ),
              ),
              const SizedBox(width: 4),
            ],
            _fitPrice(
              context,
              // Job 7 idea 1: a shimmer until the server prices the ride,
              // then its digits roll in.
              // PROMOTIONS wire: a screen reader hears both prices in one
              // sentence ("Now 230 kr, was 259 kr"), not two bare numbers.
              applied > 0
                  ? Semantics(
                      key: ValueKey('select-ride-price-spoken-${ride.id}'),
                      label: context.l10n.ridePriceNowWas(
                        _kr(pay),
                        _kr(pay + discount),
                      ),
                      excludeSemantics: true,
                      child: priceRoll,
                    )
                  : priceRoll,
            ),
          ],
        ),
        Row(
          children: [
            Expanded(child: _metaLine(ride)),
            if (discount > 0)
              _fitPrice(
                context,
                // The spoken price above already says the old price.
                applied > 0 ? ExcludeSemantics(child: oldPrice) : oldPrice,
              ),
          ],
        ),
        // rider-80: no split worked out from a list price the tile itself
        // does not show ('…').
        if (selected &&
            _hasPrice(ride) &&
            _selection
                .walletSplitFor(_selection.moneyOf(price).amountMinor)
                .usesWallet)
          _walletLine(price),
        if (selected && _walletOtherCurrency) _walletCurrencyNote(),
        if (_outstandingFeeOf(ride) case final fee?)
          _outstandingFeeLine(ride, fee),
        if (_selection.quoteDebtFor(ride.id) case final debt?)
          _quoteDebtLine(ride, debt),
        // Owner v38 (mockup-middle-like-low-3stops): the description at
        // every stop; only the badge row comes in towards FULL.
        Text(
          ride.note,
          key: ValueKey('select-ride-note-${ride.id}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _text(
            14,
            color: _v38Grey,
            weight: FontWeight.w400,
            height: 20 / 14,
          ),
        ),
        if (!lowCard && (ride.badge != null || badgeSlot))
          _SelectRideState._reveal(
            detail,
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: ride.badge != null
                  ? _tagPill(ride)
                  : Visibility(
                      key: ValueKey('select-ride-badge-slot-${ride.id}'),
                      visible: false,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: _tagPillBox('\u00A0', star: true),
                    ),
            ),
          ),
      ],
    );
  }

  /// v38: "N min • (blue person) 4" in grey, the live pickup ETA's
  /// minutes. Owner BUSY-SPINNER (2026-12-07, "B: turning circle"): a ride
  /// booked now with no time (busy, or no ETA yet) shows a small turning
  /// circle in place of the number, then "min".
  Widget _metaLine(_RideOption ride) {
    final time = _rowTimeFor(ride);
    final noTime = time.none;
    final hasTime =
        noTime || (time.scheduled ?? '').isNotEmpty || time.minutes != null;
    return Row(
      key: ValueKey('select-ride-meta-${ride.id}'),
      children: [
        // Fable risk (320 pt, text 2.0): the parts shrink, never overflow.
        if (noTime)
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _noTimeMinutes(ride, busy: time.busy),
            ),
          )
        else if (hasTime)
          Flexible(child: _timeLine(ride, time)),
        if (hasTime)
          Padding(
            key: ValueKey('select-ride-meta-dot-${ride.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Text(
              '•',
              style: _text(12, weight: FontWeight.w400, color: _v38Dot),
            ),
          ),
        // Fable a11y: spoken "4 seats", not "4".
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              key: ValueKey('select-ride-meta-seats-label-${ride.id}'),
              label: context.l10n.rideSeatsSpoken(ride.seats),
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Icons.person_rounded,
                      key: ValueKey('select-ride-meta-person-${ride.id}'),
                      size: 15,
                      color: _v38Blue,
                    ),
                  ),
                  Text(
                    '${ride.seats}',
                    key: ValueKey('select-ride-meta-seats-${ride.id}'),
                    maxLines: 1,
                    style: _text(
                      14,
                      weight: FontWeight.w400,
                      color: _v38Number,
                      height: 20 / 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The turning circle + "min" of a ride with no time (BUSY-SPINNER B).
  /// Fable fix 3: screen readers hear the admin Busy text when [busy],
  /// else "Finding time".
  Widget _noTimeMinutes(_RideOption ride, {required bool busy}) {
    final minText = context.l10n.durMin('').trim();
    final label = busy
        ? (_zoneConfig?.busyLabel.textIn(
                Localizations.localeOf(context).languageCode,
              ) ??
              context.l10n.busyCategoryPill)
        : context.l10n.rideTimeFinding;
    return Semantics(
      key: ValueKey('select-ride-no-time-label-${ride.id}'),
      label: label,
      excludeSemantics: true,
      child: _noTimeRow(ride, minText),
    );
  }

  Widget _noTimeRow(_RideOption ride, String minText) {
    return Row(
      key: ValueKey('select-ride-no-time-${ride.id}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: SizedBox(
            width: 9,
            height: 9,
            child: CircularProgressIndicator(
              key: ValueKey('select-ride-no-time-spinner-${ride.id}'),
              strokeWidth: 1.6,
              color: _v38Grey,
              backgroundColor: const Color(0xFFC7C7CC),
            ),
          ),
        ),
        const SizedBox(width: 3),
        Text(
          minText,
          style: _text(
            14,
            weight: FontWeight.w400,
            color: _v38Grey,
            height: 20 / 14,
          ),
        ),
      ],
    );
  }

  /// v38: a grey pill (Recommended with a small star, the others plain).
  Widget _tagPill(_RideOption ride) => _tagPillBox(
    ride.badge!,
    star: ride.badgeKey == 'RECOMMENDED',
    key: ValueKey('select-ride-tag-${ride.id}'),
  );

  Widget _tagPillBox(String text, {required bool star, Key? key}) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _v38PillFill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (star) ...[
            const Icon(Icons.star_rounded, size: 14, color: _v38PillInk),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(11, weight: FontWeight.w600, color: _v38PillInk),
            ),
          ),
        ],
      ),
    );
  }
}
