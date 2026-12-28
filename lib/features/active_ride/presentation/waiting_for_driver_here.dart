// The sheet of the State in waiting_for_driver.dart, where `setState` is
// protected.
// ignore_for_file: invalid_use_of_protected_member
part of 'waiting_for_driver.dart';

/// What the driver sheet measured: how high it is closed, open and whole.
typedef _HereSizes = ({double closed, double open, double whole});

/// The ONE sheet from accept until pickup (owner 2026-12-25, Rules repo
/// plan/pictures/rider-account/SPEC-DRIVER-HERE.md): a fixed head, white
/// cards under it, three stops, a dark map behind it.
extension _WaitingHere on _WaitingForDriverState {
  /// The soft way to a stop, as the driver app's trip sheet.
  static const spring = SpringDescription(
    mass: 1,
    stiffness: 123.25,
    damping: 13,
  );

  /// Room under the content for the soft spring at the top stop.
  static const under = 64.0;

  static const _moveTime = Duration(milliseconds: 420);

  /// Closed: the head, the trip card and the driver with the plate. Open: call
  /// and chat too. Pulled up: as high as the Safety Kit button allows.
  ({double closed, double open, double full}) _hereStops(MediaQueryData media) {
    final top = _sheetCeiling(media);
    final sizes = _hereSizes ?? (closed: 326.0, open: 474.0, whole: top);
    // The plate is seen in the closed sheet, but with very large text the
    // map keeps a part of the page.
    final closed = math.min(
      sizes.closed,
      media.textScaler.scale(10) > 13 ? top * .74 : top - 40,
    );
    final open = math.max(closed + 40, math.min(sizes.open, top));
    return (
      closed: closed,
      open: open,
      full: math.max(open, math.min(sizes.whole, top)),
    );
  }

  /// The sheet the map makes room for.
  double _mapStop(MediaQueryData media) => _hereStops(media).closed;

  double _hereHeight(MediaQueryData media, int stop) {
    final stops = _hereStops(media);
    return switch (stop) {
      0 => stops.closed,
      1 => stops.open,
      _ => stops.full,
    };
  }

  void _noteHereStop(MediaQueryData media, double offset) {
    for (final stop in [0, 1, 2]) {
      if ((_hereHeight(media, stop) - offset).abs() > 1.5) continue;
      _hereAt = stop;
      return;
    }
  }

  void _moveHere(int stop) {
    final media = MediaQuery.maybeOf(context);
    if (media == null || !_sheetController.hasClient) return;
    _hereAt = stop;
    if (stop == 0) _hereToTop();
    _slideSheet(_hereHeight(media, stop));
  }

  void _slideSheet(double height) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    unawaited(
      _sheetController.animateTo(
        SheetOffset.absolute(height),
        duration: still ? const Duration(milliseconds: 1) : _moveTime,
        curve: HerePushCard.curve,
      ),
    );
  }

  /// A closed sheet starts at its first card.
  void _hereToTop() {
    final scroll = _hereScroll;
    if (scroll == null || !scroll.hasClients || scroll.offset <= 0) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      scroll.jumpTo(0);
      return;
    }
    unawaited(
      scroll.animateTo(0, duration: _moveTime, curve: HerePushCard.curve),
    );
  }

  /// The driver is here: it opens by itself, once in a ride. Closed by the
  /// rider, it never does again.
  void _openHereByItself() {
    if (_hereSelfOpened || _isInTrip) return;
    _hereSelfOpened = true;
    _openFoldedSheet();
  }

  /// T20: the same sheet stays when the trip begins, only its rows change.
  /// On the trip it rests open (STEP-5-in-trip.png), as the older trip
  /// panel rested on its middle stop: opened on a trip it starts there, and
  /// when the trip begins it goes there, whatever stop it was at.
  void _followHere() {
    final before = _hereOnTrip;
    final onTrip = _isInTrip;
    _hereOnTrip = onTrip;
    if (before == null) {
      _revealOpen.value = onTrip;
      if (onTrip) _hereAt = 1;
      return;
    }
    if (before || !onTrip) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isInTrip) _moveHere(1);
    });
  }

  /// Reads where the cards end, after layout.
  void _measureHere(MediaQueryData media) {
    RenderBox? box(GlobalKey key) =>
        switch (key.currentContext?.findRenderObject()) {
          final RenderBox b when b.hasSize => b,
          _ => null,
        };
    final list = box(_hereListKey);
    final last = box(_hereLastKey);
    final head = _headerKey.currentContext?.size?.height;
    if (list == null || last == null || head == null) return;
    final top = head + 14;
    double y(RenderBox card) =>
        card.localToGlobal(Offset.zero, ancestor: list).dy;
    final driverEnd = top + y(last) + last.size.height;
    final contact = box(_hereContactKey);
    var openEnd = driverEnd + HereLook.gap;
    if (contact != null) {
      // Its height once the push is over.
      final cards = _hereCards(_hereContactKey.currentContext!) ?? contact;
      openEnd = top + y(contact) + cards.size.height + HereLook.gap;
    }
    final sizes = (
      closed: driverEnd + HereLook.peek,
      open: openEnd + HereLook.openPeek - HereLook.gap,
      whole: top + list.size.height + 14 + media.padding.bottom,
    );
    final old = _hereSizes;
    if (old != null &&
        (old.closed - sizes.closed).abs() < .1 &&
        (old.open - sizes.open).abs() < .1 &&
        (old.whole - sizes.whole).abs() < 1) {
      return;
    }
    final before = _hereHeight(media, _hereAt);
    setState(() => _hereSizes = sizes);
    if ((_hereHeight(media, _hereAt) - before).abs() < .1) return;
    // It rests on a stop that moved: it goes with it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _sheetMoving) return;
      if (_sheetController.hasClient) {
        _slideSheet(_hereHeight(MediaQuery.of(context), _hereAt));
      }
    });
  }

  static RenderBox? _hereCards(BuildContext contact) {
    RenderBox? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget.key == const ValueKey('here-contact-cards')) {
        final box = element.renderObject;
        if (box is RenderBox && box.hasSize) found = box;
        return;
      }
      element.visitChildren(visit);
    }

    contact.visitChildElements(visit);
    return found;
  }

  void _onHereContactChanged(bool message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureContent();
      if (message) _showHereMessage();
    });
  }

  /// On a small phone, or with large text, the open sheet cannot be as high
  /// as its message: the cards slide until all of it is seen.
  void _showHereMessage() {
    final media = mounted ? MediaQuery.maybeOf(context) : null;
    final scroll = _hereScroll;
    final sizes = _hereSizes;
    if (media == null || sizes == null || scroll == null) return;
    if (_hereAt == 0 || !scroll.hasClients) return;
    final hidden = sizes.open - _hereHeight(media, _hereAt);
    if (hidden <= scroll.offset) return;
    if (scroll.position.isScrollingNotifier.value) return;
    unawaited(
      scroll.animateTo(
        hidden,
        duration: MediaQuery.maybeDisableAnimationsOf(context) ?? false
            ? const Duration(milliseconds: 1)
            : _moveTime,
        curve: HerePushCard.curve,
      ),
    );
  }

  /// A touch on the dark map closes the sheet. Under the Safety Kit button,
  /// which stays free.
  Widget _hereMapTouch(MediaQueryData media) => Positioned.fill(
    child: ValueListenableBuilder<bool>(
      valueListenable: _revealOpen,
      builder: (context, open, _) => !open || !_sheetController.hasClient
          ? const SizedBox.shrink()
          : PointerInterceptor(
              child: Semantics(
                button: true,
                label: MaterialLocalizations.of(
                  context,
                ).modalBarrierDismissLabel,
                child: GestureDetector(
                  key: const ValueKey('here-dark-map'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _moveHere(0),
                ),
              ),
            ),
    ),
  );

  /// The map goes dark as the sheet opens; it takes no touch itself.
  Widget _hereDarkMap(MediaQueryData media) => Positioned.fill(
    child: IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: _revealOpen,
        builder: (context, open, child) =>
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: open && _sheetController.hasClient
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: child!,
            ),
        child: FadeTransition(
          key: const ValueKey('here-dark'),
          opacity: SheetDrivenValue(
            _sheetController,
            () => _sheetController.hasClient
                ? HereLook.dimOpacity * _openness(media)
                : 0,
          ),
          child: const ColoredBox(color: HereLook.dim),
        ),
      ),
    ),
  );

  Widget _hereSheet(
    MediaQueryData media,
    MatchedDriver? driver,
    String headline,
    String subtitle,
  ) => ColoredBox(
    color: HereLook.ground,
    // From below, so that the head is drawn over the cards.
    child: Column(
      verticalDirection: VerticalDirection.up,
      children: [
        const SizedBox(height: under),
        Expanded(
          child: KeyedSubtree(
            key: _panelKey,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.axis == Axis.vertical) {
                  _hereScrolled.value = n.metrics.pixels > 1;
                }
                return false;
              },
              child: RepaintBoundary(child: _hereList(media, driver)),
            ),
          ),
        ),
        _hereHead(media, driver, headline, subtitle),
      ],
    ),
  );

  Widget _hereHead(
    MediaQueryData media,
    MatchedDriver? driver,
    String headline,
    String subtitle,
  ) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          headline,
          style: HereLook.text(
            22,
            line: 30,
            weight: FontWeight.w600,
            spacing: -.55,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          subtitle,
          style: HereLook.text(14, line: 20, color: HereLook.quiet),
        ),
        const SizedBox(height: 11),
        HereProgress(value: _stageProgress(_tracking.status)),
      ],
    );
    Widget content = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 16, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ValueListenableBuilder<bool>(
              valueListenable: _revealOpen,
              builder: (context, open, child) => Semantics(
                container: true,
                button: true,
                expanded: open,
                onTap: _toggleHere,
                child: child,
              ),
              child: words,
            ),
          ),
          const SizedBox(width: 18),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: WaitingShareButton(
              here: true,
              rideId: _rideId,
              status: _tracking.status,
              driverShown: driver != null,
            ),
          ),
        ],
      ),
    );
    // Very large text: the head takes half of the sheet at most and scrolls.
    if (media.textScaler.scale(10) > 15) {
      content = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: _sheetCeiling(media) / 2),
        child: SingleChildScrollView(primary: false, child: content),
      );
    }
    return GestureDetector(
      key: const ValueKey('here-head'),
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _toggleHere,
      child: ValueListenableBuilder<bool>(
        valueListenable: _hereScrolled,
        builder: (context, scrolled, child) => DecoratedBox(
          key: _headerKey,
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: scrolled ? HereLook.headShadow : null,
          ),
          child: child,
        ),
        child: Stack(
          children: [
            content,
            const Positioned(
              top: 9,
              left: 0,
              right: 0,
              child: Center(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: RiderLook.handle,
                    shape: StadiumBorder(),
                  ),
                  child: SizedBox(width: 36, height: 4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A touch on the head opens the closed sheet and closes the open one.
  void _toggleHere() {
    HapticFeedback.selectionClick();
    _moveHere(_revealOpen.value ? 0 : 1);
  }

  Widget _hereList(MediaQueryData media, MatchedDriver? driver) => Builder(
    builder: (context) {
      _hereScroll = PrimaryScrollController.maybeOf(context);
      return SingleChildScrollView(
        key: const ValueKey('here-list'),
        // The sheet's own scroll controller, so the drag is shared.
        primary: true,
        dragStartBehavior: DragStartBehavior.down,
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + media.padding.bottom),
        child: Column(
          key: _hereListKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _hereCardsOf(driver),
        ),
      );
    },
  );

  List<Widget> _hereCardsOf(MatchedDriver? driver) {
    const gap = SizedBox(height: HereLook.gap);
    final l = context.l10n;
    // T20 (owner 27 Dec, STEP-5-in-trip.png): after pickup the same sheet,
    // its trip card going "To <destination>", without the code, share and
    // waiting rows.
    final onTrip = _isInTrip;
    final trip = HereTripCard(
      rideName: rideNameFor(widget.rideType),
      place: onTrip
          ? l.toPlace(L10n.place(_destinationAddress))
          : l.meetAt(shortPickupPlace(_pickupAddress)),
      payment: l.herePayment(
        bookedPaymentLine(
          paymentMethod: paymentLabelFor(_payment.label),
          priceKr: _price,
          currency: widget.currency,
          walletMinor: widget.walletAmountMinor,
        ),
      ),
      onMore: _openDetails,
      // On the trip the route changes in the "…" menu.
      onAddStop: _routeEditable && !onTrip
          ? () => unawaited(_editRoute(null, RouteChangeEntry.newStop))
          : null,
      lines: onTrip ? _tripLines() : const [],
    );
    return [
      KeyedSubtree(key: driver == null ? _hereLastKey : null, child: trip),
      gap,
      if (driver != null) ...[
        KeyedSubtree(
          key: _hereLastKey,
          child: HereDriverCard(driver: driver, onTap: _openHereProfile),
        ),
        gap,
        KeyedSubtree(
          key: _hereContactKey,
          child: HereContact(
            driver: driver,
            rideId: _rideId,
            // The conversation this page keeps current.
            messages: _messages,
            onCall: TripCallsOn.isOn(_rideId) ? _callDriver : null,
            onChanged: _onHereContactChanged,
          ),
        ),
        gap,
      ] else if (!DriverProfileSettings.current.on) ...[
        HereRow(
          drawing: RiderSticker.person.asset,
          title: l.driverDetailsUnavailable,
          lines: [Text(l.driverDetailsUnavailableBody, style: HereRow.small)],
        ),
        gap,
      ],
      RideSheetCardStack(
        key: const ValueKey('here-pictures'),
        row: true,
        rideId: _rideId,
        paymentName: _payName.name,
        onDetails: _openDetails,
        active: !_tracking.status.isTerminal,
      ),
      const SizedBox(height: 8),
      // Row L-LIVE-CARD-RENEWAL-NOTE: the booked ride's card note.
      if (_shownRenewal case final renewal?)
        CardRenewalNote(
          renewal: renewal,
          timeZone: widget.timeZone,
          // The pickup zone, read once; not known = the whole body.
          payInCarOffered: _zoneCash,
          onChange: () => _changeRenewalCard(context),
          onConfirm: _confirmRenewalCard,
        ),
      if (!onTrip) ...[
        KeyedSubtree(
          key: const ValueKey('here-location'),
          child: _locationTools(driver),
        ),
        if (_tracking.showPin) ...[
          HereCodeRow(code: _tracking.pickupPin!),
          gap,
        ],
        if (_waitingFeeCounter() case final counter?) ...[counter, gap],
      ],
      HereRow(
        tapKey: const ValueKey('trip-safety-row'),
        drawing: SafetyKitMapButton.greyShield,
        title: l.safetyKit,
        end: const RiderChevron(),
        onTap: () => showRideSafetyKit(context, rideId: _rideId),
      ),
      if (_termsLines() case final lines?) ...[
        gap,
        HereRow(
          tapKey: TripTermsNote.noteKey,
          drawing: RiderSticker.document.asset,
          title: l.tripTermsTitle,
          end: const RiderChevron(),
          onTap: () => TripTermsNote.show(context, lines),
        ),
      ],
      WaitingNotesAndPin(
        notes: widget.notes,
        rideId: _rideId,
        safetyRow: false,
      ),
      // As in the older trip panel: without a driver card there is no "…"
      // on it, so ending the trip stays reachable here.
      if (onTrip && driver == null) ...[
        gap,
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey<String>('active-trip-cancel'),
            onPressed: _confirmCancel,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text(l.endTripHere),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB42318),
              side: const BorderSide(color: Color(0xFFE4B8B4)),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(25),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  /// The trip card's own lines of the older trip panel, each only when it
  /// applies: the stop price, the paused stop wait, the longer ride and the
  /// amount to pay in the car.
  List<Widget> _tripLines() {
    final l = context.l10n;
    final small = HereLook.text(13, line: 18, color: HereLook.quiet);
    return [
      if (_stops.isNotEmpty && _tracking.terms != null)
        if (TripTermsLines.stopWaitLine(_tracking.terms!) case final note?)
          Text(note, key: const ValueKey('in-trip-stop-price'), style: small),
      if (_tracking.stopAway)
        Text(
          l.stopWaitingPausedDriverAway,
          key: const ValueKey('in-trip-stop-paused'),
          style: HereLook.text(13, line: 18, weight: FontWeight.w600),
        ),
      if (_longRide?.controller case final asked?)
        LongRideAcceptedLine(controller: asked),
      if (payInCarLine(
            moveraCredit: _tracking.moveraCredit,
            payInCar: _tracking.payInCar,
            inCar: _payment.paidInCar,
            price: _price,
            currency: widget.currency,
            walletAmountMinor: widget.walletAmountMinor,
          )
          case final line?)
        Text(
          line,
          key: const ValueKey<String>('trip-pay-in-car'),
          style: HereLook.text(14, line: 19, weight: FontWeight.w700),
        ),
    ];
  }

  /// The driver's profile: the sheet where the zone has it, else the page.
  Future<void> _openHereProfile() async {
    if (_hereProfileOpening) return;
    _hereProfileOpening = true;
    try {
      final driver = _tracking.driver ?? widget.driver;
      final rideId = _rideId;
      final shown =
          DriverProfileSettings.current.on &&
          rideId != null &&
          driver != null &&
          await showDriverProfileSheet(context, tripId: rideId, driver: driver);
      if (!shown && mounted) _openProfile();
    } finally {
      _hereProfileOpening = false;
    }
  }
}
