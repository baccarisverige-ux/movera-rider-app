part of 'select_ride.dart';

/// PROMOTIONS price (contract 0.18.213): what the rider pays for [quote],
/// in whole units of its currency: its total less the server's applied
/// discount; the total itself without one. The prices the rider is shown
/// after Choose your ride, and the "price went up" checks, use this, so a
/// discount that is gone is a rise and one that appeared is not.
double _quotePay(RideQuote quote) =>
    Money(quote.payMinor, quote.currency).major;

/// What comes off [quote]'s full price, in whole units: the server's
/// applied discount, else the quote's own discount line (as before).
double _quoteOff(RideQuote quote) => Money(
  quote.appliedDiscount != null ? quote.appliedOffMinor : quote.discountMinor,
  quote.currency,
).major;

extension _SelectRideQuotes on _SelectRideState {
  /// The method the prices are asked for changed, maybe while this screen
  /// builds: looked at once, right after.
  void _onPriceMethodChanged() {
    if (_methodChangeSeen) return;
    _methodChangeSeen = true;
    scheduleMicrotask(() {
      _methodChangeSeen = false;
      if (mounted) _priceForMethod();
    });
  }

  /// The default method is known: prices held for it show.
  void _onHeldOffersShown() {
    if (!mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() {});
    _openPreferredOnce();
  }

  /// A discount may be for some methods only: prices shown for another
  /// method go and are asked again, when a discount is at stake. While a
  /// booking flow is open Set pickup asks its own price and the list is
  /// priced when the flow lets go. True: prices are asked again.
  bool _priceForMethod() {
    final circle = _bookingInFlight ? _circleRoot?.quote : null;
    if (!_selection.dropPricesOfOtherMethod(
      promotion: _promotion != null || (circle?.appliedOffMinor ?? 0) > 0,
    )) {
      return false;
    }
    // The first circle's price was for the other method too.
    _circleRoot = null;
    // ignore: invalid_use_of_protected_member
    setState(() {});
    if (_bookingInFlight) {
      _pinPriceDue = true;
      _catalogRequoteDeferred = true;
    } else {
      unawaited(_loadQuotes());
    }
    return true;
  }

  /// Said once: the price came back without its discount because of the
  /// method chosen.
  void _sayOfferLostByMethod() {
    if (!mounted || !_selection.takeOfferLostByMethod()) return;
    MoveraToast.show(context, context.l10n.promotionOfferMethod);
  }

  /// rider-r4-29: [requoteSpent] (a booking flow just released the lock)
  /// prices again right away when a quote ran out meanwhile: the expiry
  /// timer skipped it while the flow was open.
  void _scheduleExpiryRequote({bool requoteSpent = false}) {
    _expiryRequote?.cancel();
    _expiryRequote = null;
    final spent = _selection.discardExpiredQuotes();
    if (spent && requoteSpent) {
      unawaited(_loadQuotes());
      return;
    }
    final next = _selection.nextQuoteExpiry;
    if (next == null) return;
    final wait = next.difference(ServerClock.now());
    // A quote that arrived already spent is not chased in a loop; Book
    // refreshes it.
    if (wait.isNegative) return;
    _expiryRequote = Timer(wait, _onQuotesExpired);
  }

  /// fastDispatch.clients: a round in which a price got a retryable answer
  /// (503 server_busy, 429, a timeout) is asked again by itself, at the
  /// server's Retry-After or a short backoff; nothing is shown as failed
  /// while retries remain. The quote repository keeps a request still on
  /// its way for a few seconds, so a late answer is picked up by the retry
  /// without a second request.
  void _scheduleBusyRequote() {
    _busyRequote?.cancel();
    _busyRequote = null;
    final wait = _selection.busyRetry.nextWait;
    if (wait == null) return;
    _busyRequote = Timer(wait, () {
      _busyRequote = null;
      // Hidden or booking: resume (didChangeAppLifecycleState) or the
      // booking lock's release asks again.
      if (!mounted || _bookingInFlight || !_appInForeground) return;
      unawaited(_loadQuotes());
    });
  }

  /// "Try again" once the automatic retries ran out.
  void _retryBusyQuotes() {
    _selection.busyRetry.reset();
    // ignore: invalid_use_of_protected_member
    setState(() {});
    unawaited(_loadQuotes());
  }

  /// Set location moved the pin: price [ride] again from that exact point
  /// and adopt the quote, so Confirm books the price shown there. Goes
  /// through the selection, which keeps only the latest pin's answer.
  Future<SetPickupFare?> _requoteFromPin(_RideOption ride, LatLng pin) async {
    final stops = await _routeStops();
    final pending = _selection.quoteFromPin(
      stops: stops,
      rideId: ride.id,
      distanceMeters: tripStraightMeters(
        pin,
        stops,
        widget.destinationPosition,
      ),
      // R3 (owner 2026-11-20): the server keeps the quote's pickup as the
      // trip's pickup, so its address is what the driver's offer card and
      // History show. The pin's street is not known yet here; the label
      // says it is a dropped pin, never bare coordinates ("59.332600,
      // 18.064900"). Booking prices again under the confirmed address.
      pickup: droppedPinPickupAddress(pin),
      destination: widget.destinationAddress,
      pickupPoint: _SelectRideState._geoPoint(pin),
      destinationPoint: _SelectRideState._geoPoint(widget.destinationPosition),
    );
    _pinQuote = pending;
    final quote = await pending;
    if (quote == null || !mounted) return null;
    _pinQuoteAdopted = true;
    // The method changed: the first circle has this price now.
    if (pin == _pickupPosition) _circleRoot ??= (quote: quote, at: pin);
    _sayOfferLostByMethod();
    return _fareFor(quote);
  }

  SetPickupFare _fareFor(RideQuote quote) {
    // PROMOTIONS price: the total is what the rider pays.
    final total = _quotePay(quote);
    final discount = _quoteOff(quote);
    return SetPickupFare(
      totalKr: total,
      discountKr: discount,
      promotionPercent: discount > 0
          ? quote.appliedDiscount?.percentOff ?? _promotion?.percentOff
          : null,
      walletKr: Money(
        _selection.walletSplitFor(quote.payMinor).walletMinor,
        quote.currency,
      ).major,
      currency: quote.currency,
      quoteId: quote.id,
      lockMeters: quote.pickupLockMeters,
      // Fable research M1: the card hold of the pin's quote.
      cardHold: _selection.cardHoldFor(quote),
      cardHoldAgain: () => _selection.cardHoldFor(quote),
    );
  }

  ({RideQuote quote, double price})? _bookableQuote(String rideId) {
    final soon = ServerClock.now().add(_SelectRideState._quoteMargin);
    final price = _selection.authoritativePriceFor(rideId, now: soon);
    final quote = _selection.authoritativeQuotes[rideId];
    if (price == null || quote == null) return null;
    // rider-79: a quote priced at another point than the confirmed pickup
    // (a category not re-priced after the pin moved, or a pin re-quote
    // that failed) is priced again from it.
    if (!_selection.quoteIsAt(
      rideId,
      _SelectRideState._geoPoint(_pickupPosition),
    )) {
      return null;
    }
    return (quote: quote, price: price);
  }

  /// R3: whether [quote] was asked under the confirmed pickup address. Only
  /// a ride now on movera-server is checked: a booked ride is priced again
  /// under its own address when it is booked, and a quote this app holds no
  /// route for is booked with the address the booking sends.
  bool _quoteNamesPickup(RideQuote quote) =>
      _selection.createsReservation ||
      _selection.quoteNamesPickup(quote, _quotePickupLabel);

  /// After the steps the rider controls (Add card, Set pickup): the quote
  /// to book is the one the selection holds now, never the one captured
  /// before them (RIDE-1). A quote that expired meanwhile is refreshed in
  /// place from the confirmed pickup (RIDE-2). Returns null when no price
  /// can be had.
  /// PICKUP-CIRCLE-300 (owner 2026-12-14, contract.json#pickupLock.circle):
  /// the quote Set pickup showed ([SetPickupResult.fareQuoteId]) while the
  /// pin rests inside its circle, still valid for booking; its quoted route
  /// takes the pin as pickup. Null = price the pin as before.
  ({RideQuote quote, double price})? _keptQuoteAt(
    _RideOption ride,
    SetPickupResult spot,
  ) {
    final soon = ServerClock.now().add(_SelectRideState._quoteMargin);
    final root = _circleRoot;
    // Owner FINAL 2026-12-14: back inside the FIRST circle after a pin
    // re-quote, the first quote is booked again while it is still valid;
    // once it has expired the pin is priced again (null).
    if (root != null &&
        root.quote.id == spot.fareQuoteId &&
        _selection.authoritativeQuotes[ride.id]?.id != root.quote.id) {
      if (!root.quote.expiresAt.isAfter(soon)) return null;
      _selection.adoptQuote(
        ride.id,
        root.quote,
        pickupPoint: _SelectRideState._geoPoint(root.at),
      );
    }
    final price = _selection.authoritativePriceFor(ride.id, now: soon);
    final quote = _selection.authoritativeQuotes[ride.id];
    if (price == null || quote == null || quote.id != spot.fareQuoteId) {
      return null;
    }
    BookingController.movePickupWithinCircle(
      quote.id,
      spot.position.latitude,
      spot.position.longitude,
      spot.address,
    );
    return (quote: quote, price: price);
  }

  Future<({RideQuote quote, double price})?> _quoteAfterPickup(
    _RideOption ride,
  ) async {
    final pending = _pinQuote;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // A failed pin quote keeps the price shown.
      }
    }
    if (!mounted) return null;
    final current = _bookableQuote(ride.id);
    // R3: a ride now is booked with the quote's own pickup (the server
    // keeps it as the trip's pickup). A quote asked under another label
    // than the confirmed address (the pin's price) is asked again under
    // that address, so the driver sees the street the rider confirmed.
    final renamed = current != null && !_quoteNamesPickup(current.quote);
    if (current != null && !renamed) return current;
    if (!renamed) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.refreshingPrice)));
    }
    try {
      final stops = await _routeStops();
      await _selection.quoteFromPin(
        stops: stops,
        rideId: ride.id,
        distanceMeters: tripStraightMeters(
          _pickupPosition,
          stops,
          widget.destinationPosition,
        ),
        pickup: _quotePickupLabel,
        destination: widget.destinationAddress,
        pickupPoint: _SelectRideState._geoPoint(_pickupPosition),
        destinationPoint: _SelectRideState._geoPoint(
          widget.destinationPosition,
        ),
        // Stale quote (2026-11-28): the held quote failed the booking
        // margin (under 10 s left, or another point). The quote cache
        // would hand the same quote back while its batch is under 20 s
        // old, so the screen refused it and booked nothing: ask anew.
        fresh: !renamed,
      );
    } catch (_) {
      // Reported below.
    }
    if (!mounted) return null;
    _sayOfferLostByMethod();
    return _bookableQuote(ride.id);
  }

  /// R2: a new server price for [ride] from the confirmed pickup, whatever
  /// quote is held (the server did not book at that one). Null when no
  /// price can be had.
  Future<({RideQuote quote, double price})?> _repriceAtPickup(
    _RideOption ride,
  ) async {
    try {
      final stops = await _routeStops();
      await _selection.quoteFromPin(
        stops: stops,
        rideId: ride.id,
        distanceMeters: tripStraightMeters(
          _pickupPosition,
          stops,
          widget.destinationPosition,
        ),
        pickup: _quotePickupLabel,
        destination: widget.destinationAddress,
        pickupPoint: _SelectRideState._geoPoint(_pickupPosition),
        destinationPoint: _SelectRideState._geoPoint(
          widget.destinationPosition,
        ),
        fresh: true,
      );
    } catch (_) {
      return null;
    }
    if (!mounted) return null;
    return _bookableQuote(ride.id);
  }

  /// The price to book is HIGHER than the one Set pickup showed: the rider
  /// agrees to the new one first (v0.18.174: callers ask only when
  /// [priceChangeNeedsAsk]; a drop books silently). The shared v8 popup
  /// [PriceUpdatedDialog] names [ride] and shows only the new price.
  Future<bool> _acceptNewPrice(
    double shown,
    double next,
    _RideOption ride, {
    Money? hold,
  }) async {
    // rider-r4-33: the exact öre / cents ("81,50 €", "815 kr").
    String exact(double value) => formatMoney(_selection.moneyOf(value));
    return PriceUpdatedDialog.show(
      context,
      categoryName: rideNameFor(ride.name),
      price: exact(next),
      keyPrefix: 'select-ride',
      // Fable research M1: the card hold of the new price, for a card.
      holdNote: hold == null
          ? null
          : CardHoldNotice.textFor(context.l10n, hold),
    );
  }

  /// The cars are asked for while the live map shows this screen, the app is
  /// in front and no booking step covers it; they follow the pickup.
  void _syncNearbyWatch() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    final visible =
        _mapReady &&
        !_mapParked &&
        !_bookingInFlight &&
        _appInForeground &&
        (route?.isCurrent ?? true);
    if (visible) {
      _nearby.watch(
        GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude),
      );
    } else {
      _nearby.pause();
    }
  }

  /// v0.18.204 (contract.json#livePickupEta.app; Fable live ETA step 4): the
  /// live pickup ETA asks while this screen is the visible route, the app is
  /// in front, no booking step covers it, the zone's features.livePickupEta
  /// is on, the ride is for now and a pickup is known.
  void _syncLiveEta() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    final visible =
        !_bookingInFlight && _appInForeground && (route?.isCurrent ?? true);
    _liveEta.sync(
      enabled:
          (_zoneConfig?.features['livePickupEta'] ?? false) &&
          _scheduledPickup == null,
      visible: visible,
      pickup: GeoPoint(_pickupPosition.latitude, _pickupPosition.longitude),
    );
    _syncLivePulse(visible);
  }

  /// The one pulse runs only while a tile is live, the screen shows and the
  /// rider has not asked for less motion.
  void _syncLivePulse([bool? visible]) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    final shown =
        visible ??
        (!_bookingInFlight && _appInForeground && (route?.isCurrent ?? true));
    final reduce = MoveraMotion.reduced(context);
    // RIDER-CHOOSE-RIDE-V38 (Fable fix 6): the row has no pill, so the
    // pulse never starts; its code is kept (Rule 21).
    final run =
        _SelectRideState._livePulseOn && shown && !reduce && _liveEta.anyLive;
    if (run && !_livePulse.isAnimating) {
      _livePulse.repeat(reverse: true);
    } else if (!run && _livePulse.isAnimating) {
      _livePulse
        ..stop()
        ..value = 1;
    }
  }

  /// [_syncNearbyWatch] after this frame: build decides what shows, and the
  /// controller must not notify while the tree builds.
  void _scheduleNearbySync() {
    if (_nearbySyncScheduled) return;
    _nearbySyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nearbySyncScheduled = false;
      _syncNearbyWatch();
      _syncLiveEta();
    });
  }

  /// The nearby cars as map markers, under the route's pins.
  Set<Marker> _nearbyCarMarkers() {
    // Owner 2026-12-10 (map cars): the top-view car, flat on the map,
    // nose along its heading, fading in and out.
    final top = _carTopIcon;
    if (top != null) {
      return {
        for (final car in _nearby.frames())
          () {
            // On the web the map ignores rotation: the car comes turned.
            final look = MoveraVehicleMarker.look(
              top,
              car.heading ?? 0,
              onReady: () {
                if (mounted) _carTick.value++;
              },
            );
            return Marker(
              markerId: MarkerId('nearby-car-${car.key}'),
              position: LatLng(car.latitude, car.longitude),
              icon: look.icon ?? top,
              rotation: look.rotation,
              flat: true,
              alpha: car.alpha,
              anchor: const Offset(0.5, 0.5),
              zIndexInt: 1,
              consumeTapEvents: true,
            );
          }(),
      };
    }
    final icons = _carIcons;
    if (icons == null) return const <Marker>{};
    return {
      for (final car in _nearby.frames())
        () {
          final pose = NearbyCarMarker.pose(car.heading);
          return Marker(
            markerId: MarkerId('nearby-car-${car.key}'),
            position: LatLng(car.latitude, car.longitude),
            icon: pose.mirrored ? icons.left : icons.right,
            rotation: pose.rotation,
            anchor: const Offset(0.5, 0.6),
            zIndexInt: 1,
            consumeTapEvents: true,
          );
        }(),
    };
  }

  _RideOption? get _selectedRideOrNull {
    final id = _selection.selectedRideId;
    for (final ride in _allRides) {
      if (ride.id == id) return ride;
    }
    return null;
  }

  double _priceFor(_RideOption ride) =>
      _selection.priceFor(ride.id, ride.price);
}
