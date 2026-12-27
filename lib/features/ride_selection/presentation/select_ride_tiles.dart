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
    // Owner 2026-12-10: the HIGH-only top (chips, shadow, dimmed bar).
    // A list shorter than the sheet: they open over the whole way from the
    // middle, as the sheet does, so no empty space opens under the list.
    final high = _sheetSlide.drive(
      _listIsShort(media) ? _HighReveal(mid) : const _HighReveal(),
    );
    // 0 at the middle → 1 at full: the chosen ride's description and badge.
    final detail = _sheetSlide.drive(_DetailReveal(mid));
    final selectedRide = _selectedRideOrNull;
    // Owner v38 (IMG_9651): no "Rides for you" / "Premium" headings.
    // Exact-v2 mockup: one heading, "More options", before the fourth ride
    // (the first three stand alone; no other headings).
    final rides = [
      for (final e in _listEntries)
        if (e.ride != null) e,
    ];
    // Owner 2026-12-10: at HIGH the chips choose the list: Recommended (as
    // it is), Delivery (the delivery rides only) or Fastest (by pickup
    // time); only Recommended has the "More options" heading.
    final sort = _rideSortShown(rides);
    final items = sort == _RideSort.recommended
        ? [
            ...rides.take(3),
            if (rides.length > 3)
              (heading: context.l10n.rideMoreOptions, ride: null),
            ...rides.skip(3),
          ]
        : _sortedRides(rides, sort);
    // The swap reads the items' order after this frame's layout.
    // The last item is the top-rated row (job 22): it goes with the cars over
    // it, like a heading.
    // Contract v0.18.257 topRatedRow: the zone may switch the row off.
    final topRated = items.isNotEmpty && (_zoneConfig?.topRatedRowOn ?? true);
    _r5.swapItems = [for (final e in items) e.ride?.id, if (topRated) null];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _r5GlideSelected();
    });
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
                height: _handleRow,
                // Owner 2026-12-10 (competitor image 2): only a light grey
                // 36 x 5 handle, 8 under the sheet's top.
                // Plan job 10: no line under the promotion row.
                child: _promoBandPercent != null
                    ? null
                    : Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          key: const ValueKey('select-ride-grabber'),
                          width: 36,
                          height: 5,
                          decoration: BoxDecoration(
                            color: _v38Grabber,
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
              // Owner 2026-12-10 (competitor image 2): no visible title and
              // no line (screen readers keep the heading above).
              ExcludeSemantics(child: _sheetTitle()),
              // Owner 2026-12-10 (competitor image 1): at HIGH, the sort
              // chips under the handle, in the fixed header.
              // Owner 2026-12-10: only at the HIGHEST stop (MIDDLE and LOW
              // show the handle only); they fade in and out as the sheet
              // reaches or leaves HIGH.
              SizeTransition(
                key: const ValueKey('select-ride-sort-reveal'),
                sizeFactor: high,
                alignment: Alignment.topCenter,
                child: FadeTransition(
                  opacity: high,
                  child: _BarHeightProbe(
                    onHeight: (h) => _r5.chips = h,
                    child: _sortChips(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          key: _r5.listKey,
          child: Stack(
            key: const ValueKey('select-ride-list-stack'),
            children: [
              // Owner (final): as the sheet closes, the chosen row swaps
              // places with the rows above it (each item is drawn moved by
              // [_SelectRideR5.swaps]); opening swaps them back.
              // While the chosen row is swapped up from below, the list's
              // view runs [_SelectRideR5.swapRoom] below the sheet (the stack
              // clips it, and the same room at the list's end keeps its
              // scroll range): rows are painted only inside the view.
              ValueListenableBuilder<double>(
                key: const ValueKey('select-ride-list-layer'),
                valueListenable: _r5.swapRoom,
                builder: (context, room, _) => Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: -room,
                  child: ClipRect(
                    key: const ValueKey('select-ride-list-edge'),
                    clipper: _ListEdge(_r5.edge),
                    child: _PushTaps(
                      rows: _rowSlots,
                      child: PullEndFloor(
                        height: _footerHeight(media),
                        child: ListView.builder(
                          key: const ValueKey('select-ride-list'),
                          controller: scroll,
                          // Rows below the view are laid out, so the chosen one can
                          // swap in from there.
                          scrollCacheExtent: const ScrollCacheExtent.pixels(
                            1200,
                          ),
                          padding: EdgeInsets.fromLTRB(
                            _v38Inset,
                            // Exact-v2 mockup: 18 under the title's line (room for
                            // the edge badge's top half).
                            _v38ListTop,
                            _v38Inset,
                            // Owner 2026-12-23: no empty space between the end of
                            // the list and the payment part.
                            _footerHeight(media) + room,
                          ),
                          itemCount: items.length + (topRated ? 2 : 1),
                          // Each ride keeps its own row (and its price's state)
                          // when the chips reorder or filter the list.
                          findChildIndexCallback: (key) {
                            if (key is! ValueKey<String>) return null;
                            final v = key.value;
                            if (!v.startsWith('select-ride-row-')) return null;
                            final id = v.substring(16);
                            final i = items.indexWhere((e) => e.ride?.id == id);
                            return i < 0 ? null : i + 1;
                          },
                          itemBuilder: (context, index) {
                            // Exact-v2 mockup: towards FULL the list opens 28 pt
                            // more under the title (46 at FULL, 18 below).
                            if (index == 0) {
                              // Owner 2026-12-10: the chips hold HIGH's room above
                              // the list now (was 28 pt more here).
                              return const SizedBox(
                                key: ValueKey('select-ride-full-top-room'),
                              );
                            }
                            index -= 1;
                            if (index == items.length) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: _swapSlot(
                                  index,
                                  const TopRatedRow(bleed: _v38Inset),
                                ),
                              );
                            }
                            final ride = items[index].ride;
                            if (ride == null) {
                              return _swapSlot(index, _moreOptionsHeading());
                            }
                            final chosen = ride.id == _selection.selectedRideId;
                            Widget row({double foot = 0}) => _rideTile(
                              ride,
                              detail: detail,
                              // Exact-v2 mockup: no lines between the rows.
                              divider: false,
                              // Owner v38 ("Same distance between cars except
                              // first"): every card after the first keeps a badge
                              // row's room at FULL, badge or not.
                              badgeSlot: index > 0,
                              listFoot: foot,
                            );
                            // final-set-v2: the chosen card's 3.3 pt foot at LOW.
                            // Every row is built the same way, so choosing one keeps
                            // its state (its price does not roll in again).
                            return KeyedSubtree(
                              key: ValueKey('select-ride-row-${ride.id}'),
                              child: _swapSlot(
                                index,
                                AnimatedBuilder(
                                  // Only the chosen row follows the sheet (its
                                  // LOW foot); the others never rebuild on a drag
                                  // tick. Same widget either way, so choosing
                                  // keeps state.
                                  animation: chosen
                                      ? _r5.foot
                                      : kAlwaysCompleteAnimation,
                                  builder: (context, _) =>
                                      row(foot: chosen ? _r5.foot.value : 0),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Owner 2026-12-10 (competitor image 1): a soft shadow under
              // the fixed header while the list is scrolled under it.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                // Owner 2026-12-10: clearly visible, still soft.
                height: 14,
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([scroll, high, _r5.under]),
                    builder: (context, _) {
                      final scrolled =
                          scroll.hasClients &&
                          scroll.positions.last.pixels > 0.5;
                      return AnimatedOpacity(
                        key: const ValueKey('select-ride-header-shadow'),
                        opacity: _r5.under.value
                            ? 0.6
                            : scrolled
                            ? high.value
                            : 0,
                        duration: const Duration(milliseconds: 150),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x33000000),
                                Color(0x0F000000),
                                Color(0x00000000),
                              ],
                              stops: [0, 0.4, 1],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              // CHOOSE-RIDE-REDESIGN 7's title over the list moved to the
              // sheet's fixed header (exact-v2 mockup).
              // Owner (after TestFlight 92): the chosen row pushes up over
              // the list as the sheet closes and goes back to its slot as it
              // opens; at LOW it is the LOW card on the pay card.
              if (selectedRide != null)
                // The LOW card, never shown: its height makes the LOW stop
                // (in its LOW state only, so the stop never moves).
                Positioned(
                  // Positioned without a bottom: the card's own height,
                  // not the list's.
                  left: 0,
                  top: 0,
                  child: Offstage(
                    child: _BarHeightProbe(
                      onHeight: (h) =>
                          _onLowCardHeight((h * 10).roundToDouble() / 10),
                      child: SizedBox(
                        width: media.size.width - 2 * _v38Inset,
                        child: _rideTile(
                          selectedRide,
                          detail: const AlwaysStoppedAnimation<double>(0),
                          lowCard: true,
                        ),
                      ),
                    ),
                  ),
                ),
              if (selectedRide != null)
                // The same card as it is at full, never shown: where a short
                // list ends there ([_shortListHeight]).
                Positioned(
                  left: 0,
                  top: 0,
                  child: Offstage(
                    child: _BarHeightProbe(
                      onHeight: (h) => _r5.fullCard = h,
                      child: SizedBox(
                        width: media.size.width - 2 * _v38Inset,
                        child: _rideTile(
                          selectedRide,
                          detail: const AlwaysStoppedAnimation<double>(1),
                          badgeSlot: items.first.ride?.id != selectedRide.id,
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
      key: _r5.bodyKey,
      children: [
        Positioned.fill(child: body),
        // Plan job 10: the thin line under the promotion row.
        if (_promoBandPercent != null)
          Positioned(
            key: const ValueKey('select-ride-promo-line'),
            left: 0,
            right: 0,
            top: 0,
            // One physical pixel (owner 2026-12-22).
            height: 1 / media.devicePixelRatio,
            child: const IgnorePointer(
              child: ColoredBox(color: RiderLook.cardLine),
            ),
          ),
        // The handle's touch area, transparent, over the handle row and the
        // gap under it (see its height); the first card's and the chips'
        // own taps work below it.
        AnimatedBuilder(
          animation: _sheetSlide,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            top: 0,
            // Owner 2026-12-10 (handle-only top): the strip above the first
            // card (and above the chips at HIGH): the 13 pt handle row and
            // the 10 pt under it, full width; a taller area would cover the
            // first card's frame or the chips.
            height: _handleRow + _v38ListTop,
            child: Semantics(
              button: true,
              label: _sheetSlide.value > 0.98
                  ? context.l10n.showFewerRides
                  : context.l10n.showAllRides,
              child: child,
            ),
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
              child: ButtonMinHeight(height: 44, child: _busyRetryButton()),
            ),
          ),
      ],
    );
  }

  /// Exact-v2 mockup: "More options" (17 pt SemiBold, at the cards' left
  /// edge) before the second group of rides.
  /// One list item, drawn moved by its swap offset (owner, final: the
  /// chosen row swaps places with the rows above it as the sheet closes).
  /// The key sits outside the move, so it gives the item's own place.
  Widget _swapSlot(int item, Widget child) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return KeyedSubtree(
      // By ride (a heading: its place), so a row keeps its state when the
      // chips reorder the list.
      key: ValueKey(
        'select-ride-slot-${_r5.swapItems.elementAtOrNull(item) ?? 'h$item'}',
      ),
      child: ValueListenableBuilder(
        valueListenable: _r5.swaps,
        builder: (context, swaps, row) => _SwapMove(
          dy: swaps.moves[item] ?? 0,
          step: swaps.into,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 260),
          // The grey card of the ride, under its words.
          child: _r5.swapItems.elementAtOrNull(item) == null
              ? row!
              : CustomPaint(painter: const _RowGround(), child: row),
        ),
        // Its own layer: a slide only moves it, it is not painted again.
        child: _PushShadow(
          press:
              _r5.swapItems.elementAtOrNull(item) == _selection.selectedRideId
              ? _r5.press
              : null,
          child: RepaintBoundary(child: child),
        ),
      ),
    );
  }

  Widget _moreOptionsHeading() => Padding(
    key: const ValueKey('select-ride-more-options'),
    // Exact-v2 mockup: a 49 pt block between the groups.
    padding: const EdgeInsets.fromLTRB(0, 21, 0, 6),
    child: Semantics(
      header: true,
      child: Text(
        context.l10n.rideMoreOptions,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _v38RowText(17, weight: FontWeight.w600, height: 22 / 17),
      ),
    ),
  );

  /// Exact-v2 mockup: "Choose a ride", 19 pt SemiBold, centred in the
  /// sheet's fixed header, with its 1 pt line 60 under the sheet's top.
  /// Owner 2026-12-10 (competitor image 2): the sheet's top is only the
  /// handle; the visible "Choose a ride" title and its line are gone.
  Widget _sheetTitle() =>
      const SizedBox.shrink(key: ValueKey('select-ride-small-title'));

  /// The rides for [sort]: Delivery keeps only the delivery rides (in their
  /// own order); Fastest puts the soonest pickup first (rides with no time
  /// last, ties in their own order). No headings.
  List<({String? heading, _RideOption? ride})> _sortedRides(
    List<({String? heading, _RideOption? ride})> rides,
    _RideSort sort,
  ) {
    if (sort == _RideSort.delivery) {
      return [
        for (final e in rides)
          if (_isDelivery(e.ride!)) e,
      ];
    }
    double key(_RideOption ride) =>
        (_rowTimeFor(ride).minutes ?? 1 << 20).toDouble();
    final indexed = [for (var i = 0; i < rides.length; i++) (i, rides[i])];
    indexed.sort((a, b) {
      final c = key(a.$2.ride!).compareTo(key(b.$2.ride!));
      return c != 0 ? c : a.$1.compareTo(b.$1); // stable
    });
    return [for (final e in indexed) e.$2];
  }

  /// A delivery ride (Courier, Transport, the built-in Delivery): by id, or
  /// its parcel glyph.
  bool _isDelivery(_RideOption ride) =>
      const {'delivery', 'courier', 'transport'}.contains(ride.id) ||
      ride.glyphKey == 'parcel';

  /// The chips' choice as shown: Delivery falls back to Recommended when
  /// the list has no delivery ride (its chip is hidden then).
  _RideSort _rideSortShown(List<({String? heading, _RideOption? ride})> rides) {
    final sort = _r5.sort;
    if (sort == _RideSort.delivery && !rides.any((e) => _isDelivery(e.ride!))) {
      return _RideSort.recommended;
    }
    return sort;
  }

  /// Owner 2026-12-10 (decided): the HIGH chips, Bolt-like with Movera's
  /// content: Recommended (chosen at first), Delivery (box), Fastest
  /// (clock); 36 pt, radius 10, 8 pt apart, 16 pt in; the chosen one white
  /// with a 2 pt black frame, the others light grey. Delivery shows only
  /// when the list has a delivery ride.
  Widget _sortChips() {
    final l10n = context.l10n;
    final rides = [
      for (final e in _listEntries)
        if (e.ride != null) e,
    ];
    final shown = _rideSortShown(rides);
    // Large text (job C7, session A 18:45): from text 1.6 a chip grows with
    // its word (36 pt is its smallest height), never "…" or cut. Below 1.6
    // the chips are exactly as before.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    Widget chip(_RideSort value, String label, String? icon) {
      final selected = shown == value;
      return Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          key: ValueKey('select-ride-sort-${value.name}'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_r5.sort == value) return;
            // ignore: invalid_use_of_protected_member
            setState(() => _r5.sort = value);
          },
          child: Container(
            height: large ? null : 36,
            constraints: large ? const BoxConstraints(minHeight: 36) : null,
            padding: large
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 4)
                : const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: selected ? Colors.white : RiderLook.card,
              borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
              border: Border.all(
                color: selected ? _v38Frame : RiderLook.card,
                width: 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  ExcludeSemantics(
                    child: SvgPicture.asset(
                      icon,
                      width: 16,
                      height: 16,
                      colorFilter: const ColorFilter.mode(
                        RiderLook.ink,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: _v38RideText(
                    14,
                    weight: FontWeight.w500,
                    color: RiderLook.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final hasDelivery = rides.any((e) => _isDelivery(e.ride!));
    return SingleChildScrollView(
      key: const ValueKey('select-ride-sort-chips'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          // Owner 2026-12-10: Recommended first, then Delivery, Fastest.
          chip(_RideSort.recommended, l10n.rideSortRecommended, null),
          if (hasDelivery) ...[
            const SizedBox(width: 8),
            chip(
              _RideSort.delivery,
              l10n.rideSortDelivery,
              'assets/icons/solar_box.svg',
            ),
          ],
          const SizedBox(width: 8),
          chip(
            _RideSort.fastest,
            l10n.rideSortFastest,
            'assets/icons/solar_clock.svg',
          ),
        ],
      ),
    );
  }

  /// v38: a line above a plain row whose row above is a plain ride too.
  // Kept (Rule 21): exact-v2 rows have no lines; the title no longer
  // gives way to the edge badge.
  // ignore: unused_element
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
          PromotionCategory(
            id: ride.id,
            name: ride.name,
            imageKey: ride.image,
            glyph: ride.glyphKey,
          ),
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
    // final-set-v2: the LOW card's foot (3.3); the chosen list row grows
    // it near LOW.
    double lowFoot = _lowFoot,
    double listFoot = 0,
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
            // The edge badge sits half above the frame's top line.
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                key: ValueKey('select-ride-card-${ride.id}'),
                // CHOOSE-RIDE-REDESIGN 8: 340 ms ease-out, no bounce; reduce
                // motion: at once.
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : _v38FrameGlide,
                curve: _v38FrameCurve,
                constraints: const BoxConstraints(minHeight: 48),
                // Exact-v2 mockup: an unselected row sits 2 pt higher in its
                // box (23 above the name's capitals, rows 101 apart).
                // final-set-v2.png: the LOW card is 3.3 pt taller at its
                // foot (89.3; it sits on the pay card).
                padding: lowCard
                    ? _v38ChosenPadding.copyWith(
                        bottom: _v38ChosenPadding.bottom + lowFoot,
                      )
                    : selected
                    ? _v38ChosenPadding
                    : _v38RowPadding,
                decoration: BoxDecoration(
                  // Only the framed card is white of its own; the others let
                  // the white sheet through, so a row pushed against another
                  // never covers its words.
                  color: selected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(_v38Radius),
                  border: Border.all(
                    color: selected ? _v38Frame : Colors.transparent,
                    width: _v38Border,
                  ),
                ),
                child: Padding(
                  // The LOW foot goes with the sheet, never after it.
                  padding: EdgeInsets.only(bottom: listFoot),
                  child: Row(
                    // CHOOSE-RIDE-REDESIGN 3: the car centred in the row.
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Owner round 2: the white car like the other ride
                      // apps, with what tells the type apart beside it.
                      // CHOOSE-RIDE-REDESIGN 3: drawn 12 pt further left.
                      Transform.translate(
                        key: ValueKey('select-ride-car-${ride.id}'),
                        offset: const Offset(-_v38CarShiftLeft, 0),
                        child: RidePicture(
                          rideId: ride.id,
                          glyph: ride.glyphKey,
                          glyphIcon: ride.glyph,
                          imageKey: ride.image,
                        ),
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
              ),
              // Owner after TestFlight 92: the badge left the frame's edge;
              // it is a line of its own inside the frame ([_badgeLine]).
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
    // CHOOSE-RIDE-REDESIGN 2: Inter; the price the same size, pure black,
    // SemiBold.
    // Owner 2026-12-09 (choose-ride-name-price-band-sizes.png): name and
    // price 21 pt Bold; the line box stays 23 pt so the tile height is fixed.
    // Exact-v2 mockup (owner after TestFlight 92): name 18 Medium, price
    // 18 Regular, both black, on a 22 pt line.
    // Owner 2026-12-10 (weight options): name and price Roboto SemiBold.
    final titleStyle = _v38RideText(
      _v38NameSize,
      weight: FontWeight.w600,
      height: _v38LineBox / _v38NameSize,
    );
    final priceStyle = _v38RideText(
      _v38NameSize,
      // Owner (Uber reference): w500 like the name.
      weight: FontWeight.w600,
      color: _v38Price,
      height: _v38LineBox / _v38NameSize,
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
      style: priceStyle,
    );
    final oldPrice = Text(
      _kr(pay + discount),
      key: ValueKey('select-ride-old-price-${ride.id}'),
      // Owner 2026-12-09: 16 pt Medium, same 20 pt line box.
      // A price: Roboto like the rows' prices.
      style: _v38RideText(
        16,
        weight: FontWeight.w500,
        color: _v38Grey,
        height: 20 / 16,
      ).copyWith(decoration: TextDecoration.lineThrough),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // CHOOSE-RIDE-REDESIGN 2: the name, then the blue seat icon and
            // the black number right after it.
            // TestFlight 92: the name is never cut. It takes what the price
            // leaves (the only flexible child, so no Spacer halves it); the
            // seats show only when they fit after the full name.
            Expanded(child: _nameAndSeats(ride, titleStyle)),
            const SizedBox(width: 6),
            if (discount > 0) ...[
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Icon(
                  Icons.local_offer_rounded,
                  size: 12,
                  // Plan job 10: the colour chosen in admin.
                  color: switch (_promotion?.tagColour) {
                    final int c => Color(c),
                    null => _v38Green,
                  },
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
        if (_selection.quoteCardDebtFor(ride.id) case final card?)
          CardDebtQuoteLine(rideId: ride.id, debt: card),
        // Exact-v2 mockup: the other rows show their description at every
        // stop; the chosen ride's comes in towards FULL (none at LOW or
        // MIDDLE), unless its badge stands before it.
        _chosenNoteReveal(
          ride,
          selected: selected,
          lowCard: lowCard,
          detail: detail,
          // Exact-v2 mockup: 2 pt more above the description.
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    ride.note,
                    key: ValueKey('select-ride-note-${ride.id}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _v38RowText(
                      14,
                      color: _v38Grey,
                      weight: FontWeight.w400,
                      height: 15 / 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Owner after TestFlight 92 (choose-ride-badge-inside-frame.png,
        // owner's note): the chosen ride's badge is a black pill on the LAST
        // line inside the frame, under the description when it shows (FULL),
        // else under the time line; the frame grows to hold it (LOW too).
        // Owner: only at FULL (fades in with [detail]; LOW and MIDDLE keep
        // the frame's normal height).
        if (selected)
          if (_badgeOf(ride) case final badge?)
            SizeTransition(
              key: ValueKey('select-ride-badge-reveal-${ride.id}'),
              sizeFactor: detail.drive(_noteRoom),
              alignment: AlignmentDirectional.topStart,
              child: FadeTransition(
                opacity: detail.drive(_noteWords),
                child: _badgeLine(ride, badge),
              ),
            ),
        // CHOOSE-RIDE-REDESIGN 4: the old grey tag row is gone; the badge
        // shows only on the chosen ride (frame edge or before the
        // description), never under the price.
      ],
    );
  }

  /// Exact-v2 mockup: the chosen ride's description grows in with [detail]
  /// (0 at LOW and MIDDLE, 1 at FULL); kept whole when a badge stands
  /// before it (owner: FASTER must show) and on the other rows.
  Widget _chosenNoteReveal(
    _RideOption ride, {
    required bool selected,
    required bool lowCard,
    required Animation<double> detail,
    required Widget child,
  }) {
    if (!selected) return child;
    // Plan job 15 (B14): the reveal clips; 1 pt under the line keeps the
    // bottom of its letters ("Everyday ride").
    final whole = Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: child,
    );
    return SizeTransition(
      key: ValueKey('select-ride-note-reveal-${ride.id}'),
      sizeFactor: detail.drive(_noteRoom),
      alignment: AlignmentDirectional.topStart,
      child: FadeTransition(opacity: detail.drive(_noteWords), child: whole),
    );
  }

  /// The chosen ride's badge line: 6 pt under the texts above, the pill
  /// 20 tall, radius 4, 11 pt bold letter-spaced (RideBadgeVariant.line);
  /// it stays (no closing animation).
  Widget _badgeLine(
    _RideOption ride,
    ({String word, Color colour, bool always}) badge,
  ) => Padding(
    // 6 pt under the description's letters: its own 1 pt (B14) and these 5.
    padding: const EdgeInsets.only(top: 5),
    child: KeyedSubtree(
      key: ValueKey('select-ride-badge-${ride.id}'),
      child: RideBadge(
        word: badge.word,
        colour: badge.colour,
        always: true,
        variant: RideBadgeVariant.line,
      ),
    ),
  );

  /// The ride's name in full and, when there is room after it, the seats
  /// (TestFlight 92). A name wider than the room shrinks to fit (large
  /// text, 320 pt), never "Mo…".
  Widget _nameAndSeats(_RideOption ride, TextStyle style) {
    final name = rideNameFor(ride.name);
    return LayoutBuilder(
      builder: (context, constraints) {
        final nameWidth = _lineWidth(name, style);
        final seatsWidth =
            _lineWidth('${ride.seats}', _v38SeatsStyle) +
            _seatsIconRoom * MediaQuery.textScalerOf(context).scale(1);
        final showSeats = nameWidth + seatsWidth <= constraints.maxWidth;
        final text = Text(
          name,
          key: ValueKey('select-ride-title-${ride.id}'),
          maxLines: 1,
          softWrap: false,
          style: style,
        );
        // The line box stays the name's 23 pt (scaled) even when the name
        // shrinks, so every row keeps its height.
        return ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.textScalerOf(context).scale(_v38LineBox),
          ),
          // Owner: the seats sit on the name's baseline (when they show
          // the name is never scaled down, so its baseline is its own).
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              // With the seats the name fits as it is: a plain Text, whose
              // baseline the row aligns the seats to (a FittedBox reports
              // none). Alone, a long name may still shrink to fit.
              if (showSeats)
                Flexible(child: text)
              else
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: text,
                  ),
                ),
              if (showSeats) _seats(ride),
            ],
          ),
        );
      },
    );
  }

  /// Line 2 (CHOOSE-RIDE-REDESIGN 2): "12:39 · 6 min" in grey (arrival
  /// clock · pickup minutes), the scheduled time, or no time: the label
  /// only (TestFlight 92). The seats moved to line 1.
  Widget _metaLine(_RideOption ride) {
    final time = _rowTimeFor(ride);
    // The line keeps its 22 pt box (scaled) when a narrow phone shrinks the
    // time to make room for a feature icon, so every row keeps its height.
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.textScalerOf(context).scale(_v38LineBox),
      ),
      child: Row(
        key: ValueKey('select-ride-meta-${ride.id}'),
        children: [
          // Fable risk (320 pt, text 2.0): the parts shrink, never overflow.
          if (time.none)
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _noTimeMinutes(ride, busy: time.busy),
              ),
            )
          else
            Flexible(child: _timeLine(ride, time)),
          // Owner 2026-12-10 (mockup): the 4 feature icons sit on the time
          // line, right after "6 min", centred on its text.
          if (_featureIcon(ride.id) case final feature?) ...[
            const SizedBox(width: _featureGap),
            Icon(
              feature,
              key: ValueKey('select-ride-feature-${ride.id}'),
              size:
                  _v38SeatIconSize *
                  _featureSize *
                  MediaQuery.textScalerOf(context).scale(1),
              color: _featureInk,
            ),
          ],
        ],
      ),
    );
  }

  /// Line 1: the blue seat icon and the number in black, after the name.
  /// Owner 2026-12-10: the icon is exactly as tall as the name's small
  /// letters (the ride font's x-height) and stands on the name's baseline; the
  /// number is a little smaller (85% of the icon), on the same baseline.
  /// Fable a11y: spoken "4 seats", not "4".
  Widget _seats(_RideOption ride) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final icon = _v38SeatIconSize * scale;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: Semantics(
        key: ValueKey('select-ride-meta-seats-label-${ride.id}'),
        label: context.l10n.rideSeatsSpoken(ride.seats),
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            // The icon font's baseline is its box's bottom, and the person's
            // ink ends 85/512 of the size above it: drawn that much lower so
            // the ink stands on the baseline (layout unchanged).
            Transform.translate(
              offset: Offset(
                0,
                icon * _seatIconInkFoot - _seatIconLift * scale,
              ),
              child: CustomPaint(
                key: ValueKey('select-ride-meta-person-${ride.id}'),
                size: Size.square(icon),
                // T13 (APPROVED-ride-choice): line_user's person, filled
                // royal blue, standing where the old one stood.
                painter: const RiderPersonFilled(
                  field: 22,
                  footAt: 1 - _seatIconInkFoot,
                ),
              ),
            ),
            const SizedBox(width: 1),
            // Drawn as high as the name's letters (see [_seatDigitLift]).
            Transform.translate(
              offset: Offset(0, -_seatDigitLift * scale),
              child: Text(
                '${ride.seats}',
                key: ValueKey('select-ride-meta-seats-${ride.id}'),
                maxLines: 1,
                style: _v38SeatsStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Owner 2026-12-10 (mockup): only Priority, Business, Pet and Wheelchair
  /// show a small icon, on the time line after "6 min"; every other ride
  /// shows none.
  static IconData? _featureIcon(String rideId) => switch (rideId) {
    'priority' => Icons.bolt_rounded,
    // The pay row's business briefcase (ride_profile_switch.dart). Owner
    // 2026-12-12: the live "Business" row is category id `premium`.
    'business' || 'premium' => Icons.business_center_rounded,
    'pet' => Icons.pets_rounded,
    'wheelchair' => Icons.accessible_rounded,
    _ => null,
  };

  /// The first row is the chosen ride and shows its badge on the frame
  /// edge.
  // Kept (Rule 21): exact-v2 rows have no lines; the title no longer
  // gives way to the edge badge.
  // ignore: unused_element
  bool _edgeBadgeOnFirst(List<({String? heading, _RideOption? ride})> rows) {
    final first = rows.isEmpty ? null : rows.first.ride;
    return first != null && (_badgeOf(first)?.always ?? false);
  }

  /// CHOOSE-RIDE-REDESIGN 4 (owner R1/R2/R5): [ride]'s badge when it is
  /// the chosen ride, its badge is on and has a word, and it is not Busy
  /// (Busy > price > ETA > badge: the badge goes first).
  ({String word, Color colour, bool always})? _badgeOf(_RideOption ride) {
    if (ride.id != _selection.selectedRideId || _busyFor(ride)) return null;
    final item = _selection.rides().where((r) => r.id == ride.id).firstOrNull;
    if (item == null) return null;
    final word = rideBadgeTextFor(
      item,
      L10n.current.localeName.split('_').first,
    );
    if (word == null || word.trim().isEmpty) return null;
    return (
      word: word,
      // Exact-v2 mockup: the built-in badge is black with white text; an
      // admin's badge keeps its colour.
      colour: item.badgeFromServer
          ? badgeColourOf(item.badgeColour)
          : _v38BuiltInBadge,
      // A built-in badge (no server object): RECOMMENDED on the frame
      // edge, FASTER before the description.
      always: item.badgeFromServer
          ? item.badgeAlways
          : builtInBadgeKeyOf(item) == 'RECOMMENDED',
    );
  }

  /// A ride with no time (owner, after TestFlight 92, approved mockup
  /// top-bar-grey-full-screen.png): the turning circle, then "min"; no
  /// "Busy" word on this screen. Screen readers hear the admin Busy text
  /// when [busy], else "Finding time".
  Widget _noTimeMinutes(_RideOption ride, {required bool busy}) {
    final label = busy
        ? (_zoneConfig?.busyLabel.textIn(
                Localizations.localeOf(context).languageCode,
              ) ??
              context.l10n.busyCategoryPill)
        : context.l10n.rideTimeFinding;
    final style = _v38RideText(
      16,
      weight: FontWeight.w400,
      color: _v38Grey,
      height: _v38LineBox / 16,
    );
    return Semantics(
      key: ValueKey('select-ride-no-time-label-${ride.id}'),
      label: label,
      excludeSemantics: true,
      child: Row(
        key: ValueKey('select-ride-no-time-${ride.id}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(
                key: ValueKey('select-ride-no-time-spinner-${ride.id}'),
                strokeWidth: 1.8,
                color: _v38Grey,
                backgroundColor: RiderLook.cardLine,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            context.l10n.durMin('').trim(),
            maxLines: 1,
            softWrap: false,
            style: style,
          ),
        ],
      ),
    );
  }

  /// v38: a grey pill (Recommended with a small star, the others plain).
  // Kept (Rule 21): CHOOSE-RIDE-REDESIGN 4 draws the RideBadge instead.
  // ignore: unused_element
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

/// The ride text's (Roboto) x-height and cap height (units per em 2048:
/// 1082 and 1456).
const double _rideXHeight = 1082 / 2048, _rideCapHeight = 1456 / 2048;

/// Material Icons' person_rounded: its ink is 342/512 of the size tall and
/// ends 85/512 of the size above the font's baseline.
const double _seatIconInk = 342 / 512, _seatIconInkFoot = 85 / 512;

/// Roboto in the rows' 26 pt line box is drawn this far above the line's
/// computed baseline (measured on an 8x render: 0.55 pt for the name and
/// the number alike); the icon is lifted as much so its ink stands on the
/// letters as drawn.
const double _seatIconLift = 0.69;

/// The number (Roboto 10.1 on a 1.2 line) is drawn 0.3 pt under the computed
/// baseline, the name 0.55 above it (8x render): lifted the difference so
/// both stand on the same drawn baseline; layout (and row height) as is.
const double _seatDigitLift = 0.85;

/// The seat icon: its ink as tall as the name's x-height (16 pt: 12.7).
const double _v38SeatIconSize = _v38NameSize * _rideXHeight / _seatIconInk;

/// The seats number: its digits 85% of the icon's ink (16 pt: 10.1).
const double _v38SeatsSize =
    0.85 * _v38NameSize * _rideXHeight / _rideCapHeight;

/// The seats number's style (line 1, after the name).
TextStyle get _v38SeatsStyle => _v38RideText(
  _v38SeatsSize,
  weight: FontWeight.w500,
  color: _v38Number,
  height: 1.2,
);

/// The seat icon's room before the number: 6 padding + the icon + 1 gap.
const double _seatsIconRoom = 7 + _v38SeatIconSize;

/// The time line's feature icon (owner 2026-12-10): a little bigger than the
/// blue person (x 1.2), #1C1C1E, 6 pt after "6 min".
const double _featureSize = 1.2;
const double _featureGap = 6;
const Color _featureInk = RiderLook.ink;

/// Exact-v2 mockup: the name, price and time lines' box.
const double _v38LineBox = 26;

/// Exact-v2 mockup: the built-in RECOMMENDED / FASTER badge's fill.
// Owner (Uber "Item delivery" tag): light grey with dark text (was black).
const Color _v38BuiltInBadge = RiderLook.softButton;

/// Owner 2026-12-10: the HIGH chips (in their order).
enum _RideSort { recommended, delivery, fastest }

/// Owner 2026-12-10: 0 until the last 15% of the way to HIGH, 1 at HIGH:
/// the HIGH-only top (chips, shadow, dimmed address bar).
class _HighReveal extends Animatable<double> {
  const _HighReveal([this.from = 0.85]);

  final double from;

  @override
  double transform(double t) =>
      from >= 1 ? 1 : ((t - from) / (1 - from)).clamp(0.0, 1.0);
}
