part of 'select_ride.dart';

extension _SelectRideBookingHelpers on _SelectRideState {
  /// rider-r4-35: prices [ride] again after Review changes outlasted its
  /// quote; a different price is agreed to first. Null: nothing to save.
  Future<double?> _requoteReviewed(_RideOption ride, double reviewed) async {
    final bookable = await _quoteAfterPickup(ride);
    if (!mounted) return null;
    if (bookable == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.priceUnavailableRefreshing)),
      );
      return null;
    }
    // v0.18.174: only a rise is asked; a drop saves the lower price.
    if (priceChangeNeedsAsk(
          _selection.moneyOf(reviewed),
          // PROMOTIONS price: [reviewed] is what the rider pays; so is this.
          Money(bookable.quote.payMinor, bookable.quote.currency),
        ) &&
        !await _acceptNewPrice(reviewed, _quotePay(bookable.quote), ride)) {
      return null;
    }
    return mounted ? bookable.price : null;
  }

  /// PROMOTIONS wire (0.18.213, 409 `discount_not_available`): says the
  /// offer ended and prices Choose your ride again; the quotes that held
  /// the discount are not kept.
  void _offerEnded() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: const ValueKey('booking-offer-ended'),
        content: Text(context.l10n.promotionOfferEnded),
      ),
    );
    _selection.forgetQuoteAnswers();
    // ignore: invalid_use_of_protected_member
    setState(() {});
    unawaited(_loadQuotes());
  }

  /// The picked airport terminal was taken away between the price and the
  /// booking (airport_point_invalid). Nothing was booked: the terminal is
  /// forgotten and the rider goes back to choose, as on the first price.
  Future<void> _airportPointGone() async {
    final stops = await _routeStops();
    forgetAirportTerminals([
      for (final at in [_pickupPosition, widget.destinationPosition])
        (at.latitude, at.longitude),
      for (final stop in stops) (stop.latitude, stop.longitude),
    ]);
    if (!mounted) return;
    MoveraToast.show(context, context.l10n.airportChooseTerminal);
    unawaited(Navigator.of(context).maybePop());
  }

  /// Fable research M1 (409 `card_hold_changed`): says the amount held on
  /// the card changed and prices Choose your ride again, as [_offerEnded].
  void _cardHoldChanged() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        key: const ValueKey('booking-card-hold-changed'),
        content: Text(context.l10n.cardHoldChanged),
      ),
    );
    // The credit may be less than this phone knew: read it again too.
    unawaited(_loadWalletBalance());
    _selection.forgetQuoteAnswers();
    // ignore: invalid_use_of_protected_member
    setState(() {});
    unawaited(_loadQuotes());
    // The credit may have covered less than this phone thought.
    unawaited(_loadWalletBalance());
  }

  String? _driverNote(String? extra) {
    final parts = <String>[
      if (extra != null && extra.trim().isNotEmpty) extra.trim(),
      ..._notes.selected,
    ];
    if (parts.isEmpty) return extra;
    return parts.join(' · ');
  }

  void _releaseRouteWork() {
    _bookingInFlight = false;
    _expiryRequote?.cancel();
    _expiryRequote = null;
    _selection.cancelPendingQuotes();
  }

  /// [work], or a TimeoutException after [limit]; the timer is cancelled
  /// when the categories close (no timer outlives the screen).
  Future<T> _limited<T>(Future<T> work, Duration limit) {
    final done = Completer<T>();
    late final Timer timer;
    timer = Timer(limit, () {
      _homeLimits.remove(timer);
      if (!done.isCompleted) done.completeError(TimeoutException(null));
    });
    _homeLimits.add(timer);
    work.then(
      (value) {
        timer.cancel();
        _homeLimits.remove(timer);
        if (!done.isCompleted) done.complete(value);
      },
      onError: (Object e) {
        timer.cancel();
        _homeLimits.remove(timer);
        if (!done.isCompleted) done.completeError(e);
      },
    );
    return done.future;
  }

  /// Where the rider's Home is, so Set pickup can offer a "Near Home" spot.
  /// Best effort: no Home, or a slow lookup, simply means no such spot.
  Future<LatLng?> _homePosition() async {
    try {
      final places = AppScope.instance.savedPlaces;
      await _limited(places.hydrate(), const Duration(milliseconds: 600));
      final home = places.shortcuts().where((p) => p.kind == 'home');
      if (home.isEmpty) return null;
      final geocoding = switch (widget.geocoding) {
        final AppGeocoding own => own,
        _ => AppScope.instance.geocoding,
      };
      final found = await _limited(
        geocoding.geocodeAddress(home.first.subtitle),
        const Duration(milliseconds: 900),
      );
      if (found == null) return null;
      return LatLng(found.point.latitude, found.point.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<void> _lookUpPickupAirport() async {
    final at = _pickupPosition;
    final repo = widget.airports ?? AppScope.instance.airports;
    // The list the search already loaded: no extra call when the pickup is
    // at no known airport (or the list is not loaded yet).
    final near =
        widget.airports != null ||
        repo.known.any(
          (a) =>
              metersBetween(a.center, GeoPoint(at.latitude, at.longitude)) <=
              a.radiusMeters,
        );
    if (!near) return;
    try {
      final airport = await repo.at(at.latitude, at.longitude);
      if (mounted) _pickupAirport = (at: at, airport: airport);
    } catch (_) {
      // Not known: Set pickup checks by itself, as before.
    }
  }

  /// The airport at the pickup Set pickup opens with, when already known.
  AirportPickup? get _knownPickupAirport {
    final known = _pickupAirport;
    if (known == null || known.at != _pickupPosition) return null;
    return known.airport;
  }

  Future<SetPickupResult?> _openSetPickup(
    _RideOption ride, {
    String? confirmLabel,
    DateTime? scheduledPickup,
    bool holdOnConfirm = false,
  }) async {
    // Fable 2026-12-15: Set pickup waited up to 1.5 s for Home's point
    // after Select. Asked when the categories opened; used when known.
    final home = _homeKnown;
    final quote = _selection.authoritativeQuotes[ride.id];
    _circleRoot = quote == null ? null : (quote: quote, at: _pickupPosition);
    final promotion = _promotion;
    final applied = _appliedDiscountFor(ride);
    _pinPriceDue = false;
    SetPickupPayment paymentLine({bool newPrice = false}) {
      final item = _selection.selectedPaymentItem();
      return SetPickupPayment(
        brand: item?.brand ?? 'cash',
        name: item?.name ?? context.l10n.payCash,
        detail: item?.detail ?? '',
        newPrice: newPrice,
      );
    }

    return SetPickupPage.open(
      context,
      initialPosition: _pickupPosition,
      initialAirport: _knownPickupAirport,
      initialAddress: _pickupAddress,
      destinationAddress: widget.destinationAddress,
      destinationPosition: widget.destinationPosition,
      stops: [for (final stop in _locatedStops) stop.address],
      ride: SetPickupRide(
        rideId: ride.id,
        name: ride.name,
        image: ride.image,
        seats: ride.seats,
        etaMin: ride.etaMin,
        tripMinutes: _tripMinutes(),
        pickupMinutes: _pickupMinutes(ride),
      ),
      // PROMOTIONS price (0.18.213): with the server's applied discount
      // the box shows the full price, the discount and what the rider
      // pays, the same numbers as the ride row; without one it is as
      // before.
      fare: SetPickupFare(
        totalKr: _priceFor(ride) - applied,
        walletKr: _selection.walletAppliedKr(_priceFor(ride) - applied),
        discountKr: applied > 0 ? applied : _discountFor(ride),
        promotionPercent: applied > 0
            ? quote?.appliedDiscount?.percentOff ?? promotion?.percentOff
            : quote != null && quote.discountMinor > 0
            ? promotion?.percentOff
            : null,
        currency: _selection.currency,
        // v0.18.174: the quote whose price Set pickup shows first.
        quoteId: quote?.id,
        // PICKUP-CIRCLE-300: its circle, around the pickup it was priced at.
        lockMeters: quote?.pickupLockMeters ?? 0,
        // Fable research M1: the card hold of that quote (shown for card).
        cardHold: quote == null ? null : _selection.cardHoldFor(quote),
        cardHoldAgain: quote == null
            ? null
            : () => _selection.cardHoldFor(quote),
      ),
      payment: paymentLine(),
      brandMark: _brandMark,
      onChangePayment: () async {
        await _showPaymentPicker();
        if (!mounted) return null;
        _priceForMethod();
        final due = _pinPriceDue;
        _pinPriceDue = false;
        return paymentLine(newPrice: due);
      },
      onRequote: (pin) => _requoteFromPin(ride, pin),
      // The street under the pin from the geocoder this screen was given.
      geocoding: switch (widget.geocoding) {
        final AppGeocoding own => own,
        _ => null,
      },
      fareAfterPaymentChange: (fare) => SetPickupFare(
        totalKr: fare.totalKr,
        discountKr: fare.discountKr,
        promotionPercent: fare.promotionPercent,
        walletKr: _selection.walletAppliedKr(fare.totalKr),
        currency: fare.currency,
        quoteId: fare.quoteId,
        lockMeters: fare.lockMeters,
        cardHold: fare.cardHoldAgain == null
            ? fare.cardHold
            : fare.cardHoldAgain!(),
        cardHoldAgain: fare.cardHoldAgain,
      ),
      initialBagLevel: _notes.bagLevel,
      home: home,
      initialIsCurrentLocation: !_pickupConfirmed && !widget.pickupIsFallback,
      positionIsFallback: widget.pickupIsFallback && !_pickupConfirmed,
      confirmLabel: confirmLabel,
      scheduledPickup: scheduledPickup,
      holdOnConfirm: holdOnConfirm,
      showChangeCategory:
          _preferredOpened && ride.id == widget.preferredCategoryId,
    );
  }

  /// [_locateStops], looked up once per screen and shared by quoting and
  /// booking so both price the same route.
  Future<List<RouteStop>> _routeStops() {
    if (widget.stops.every((stop) => stop.trim().isEmpty)) {
      return Future.value(const <RouteStop>[]);
    }
    return _stopsLookup ??= _locateStops();
  }

  /// Live test 2026-10-26: the server keeps one live ride per rider and
  /// refuses a booking with `active_trip_exists` while one is still going,
  /// for example a ride this device lost track of. That ride is opened
  /// instead of the "check the fare" message, which sent the rider back to
  /// a price that was never the problem.
  Future<void> _openRideAlreadyGoing() async {
    final trip = await (widget.booking ?? BookingController())
        .adoptRideAlreadyGoing(activeTrips: widget.activeTrips);
    if (!mounted) return;
    final coordinator = RideRestoreCoordinator.instance;
    final surface = coordinator.surfaceFor(trip);
    if (trip == null ||
        (surface != RestoredSurface.finding &&
            surface != RestoredSurface.waiting)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.rideAlreadyGoing)));
      unawaited(_loadQuotes());
      return;
    }
    await _openGoingRide(trip);
  }

  /// Opens the page of [trip], the ride the server has. [told]: the rider
  /// reads that it is the ride already going.
  Future<void> _openGoingRide(SavedTrip trip, {bool told = true}) async {
    final coordinator = RideRestoreCoordinator.instance;
    AppLog.info('booking.opened_active_trip', extra: {'rideId': trip.rideId});
    if (told) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.rideAlreadyGoingOpened)),
      );
    }
    final finding = coordinator.surfaceFor(trip) == RestoredSurface.finding;
    if (finding) SheetCoordinator.instance.open(RideSheet.finding);
    try {
      await Navigator.push(
        context,
        RideStageTransition(
          coordinator.pageFor(trip),
          settings: RouteSettings(
            name: finding
                ? AppRoutes.findingDriver
                : AppRoutes.waitingForDriver,
          ),
        ),
      );
    } finally {
      if (finding) SheetCoordinator.instance.close(RideSheet.finding);
    }
  }

  /// The generic Card row with no saved card behind it. Fable plan step 16
  /// (owner order): the app has no card form of its own (a card is added
  /// only through Stripe's sheet, not in this build), so nothing opens and
  /// the booking stops (null). The row is only offered with a saved card.
  Future<SavedCard?> _addCardFirst() async => null;
}
