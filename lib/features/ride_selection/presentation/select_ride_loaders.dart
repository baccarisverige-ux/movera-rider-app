// ignore_for_file: invalid_use_of_protected_member

part of 'select_ride.dart';

// Choose your ride: the loads (zone config, pins, cards, road, quotes, cars, wallet).
// Moved out of select_ride.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

/// F2: the newest zone config request per Choose a ride.
final Expando<int> _zoneConfigRequests = Expando<int>('zoneConfigRequests');

extension _SelectRideLoaders on _SelectRideState {
  Future<void> _loadZoneConfig() async {
    // F2 (Fable): latest wins. An answer for an older request or another
    // pin is dropped.
    final request = (_zoneConfigRequests[this] ?? 0) + 1;
    _zoneConfigRequests[this] = request;
    final from = _pickupPosition;
    bool stale() =>
        !mounted ||
        _zoneConfigRequests[this] != request ||
        from != _pickupPosition;
    try {
      final config = await AppScope.instance.riderConfig.forTrip(
        currency: _selection.currency,
        pickupLat: from.latitude,
        pickupLng: from.longitude,
      );
      if (stale()) return;
      if (config == null) {
        _platformPayUnknown();
        return;
      }
      setState(() {
        _zoneConfig = config;
        _selection.setZonePaymentMethods(config.paymentMethods);
        _selection.setPaymentOptions(config.paymentOptions);
      });
      // W3 (Fable M2): the wallet row needs this zone's public key.
      // Awaited so a booking can wait for it (F1).
      await _checkPlatformPay(config.zoneId);
    } catch (error) {
      AppLog.warning(
        'select_ride.zone_config_failed',
        extra: {'error': '$error'},
      );
      if (!stale()) _platformPayUnknown();
    }
  }

  Future<void> _loadRoutePins() async {
    final pins = await Future.wait([
      RouteEndpointMarker.createIcon(pickup: true),
      RouteEndpointMarker.createIcon(pickup: false),
    ]);
    if (!mounted) return;
    setState(() {
      _pickupPin = pins[0];
      _destinationPin = pins[1];
    });
  }

  /// Saved cards first (they are payment methods too), then the remembered
  /// default when nothing was handed in.
  Future<void> _loadSavedCards(String? paymentName) async {
    try {
      await _selection.loadSavedCards();
      if (paymentName != null) {
        _selection.selectPaymentNamed(paymentName);
      } else {
        await _selection.restoreDefaultPayment();
      }
    } catch (error) {
      AppLog.warning(
        'select_ride.payment_load_failed',
        extra: {'error': '$error'},
      );
    }
    _selection.defaultPaymentRead();
    if (mounted) setState(() {});
  }

  /// uat-r1/A14: the straight first paint is replaced by the road through
  /// every stop (also late); a failure keeps what is drawn.
  Future<void> _refreshRoadRoute() async {
    final from = _pickupPosition;
    final stops = _locatedStops;
    final route = await roadTripLine(
      from: from,
      stops: stops,
      to: widget.destinationPosition,
    );
    if (!mounted || route == null) return;
    // The pickup or the stops changed meanwhile: the newer request draws.
    if (from != _pickupPosition || !identical(stops, _locatedStops)) return;
    setState(() {
      _roadRoutePoints = route.points;
      _roadApproximate = route.approximate;
    });
    // Owner N6: a road that answers after the rider pinched or panned the
    // map leaves their camera alone (it snapped back to the overview).
    if (AppScope.instance.maps.movedByHand) return;
    // The road may reach past the straight line: frame it.
    unawaited(_fitRoute());
  }

  Future<void> _loadQuotes() async {
    final generation = _selection.beginQuotes();
    // Quotes include the stops (audit finding B7, contract §3), so the price
    // shown is the price of the route booked.
    final stops = await _routeStops();
    if (!mounted) return;
    final round = _selection.loadQuotes(
      stops: stops,
      generation: generation,
      pickup: _quotePickupLabel,
      destination: widget.destinationAddress,
      distanceMeters: tripStraightMeters(
        _pickupPosition,
        stops,
        widget.destinationPosition,
      ),
      pickupPoint: _SelectRideState._geoPoint(_pickupPosition),
      destinationPoint: _SelectRideState._geoPoint(widget.destinationPosition),
      // Step 1c: each answered batch shows at once. The controller calls
      // this only while this round is the current one.
      onProgress: () {
        if (mounted) setState(() {});
      },
    );
    // Rider job 7 idea 1: one rebuild as the round starts, so the tiles
    // see which rides are being priced (isQuoting) and show the shimmer.
    setState(() {});
    await round;
    if (!mounted) return;
    unawaited(_refreshRoadRoute()); // v0.18.167: the quote's Google route
    // v0.18.44 §67: a drop-off too close to the pickup is not a ride; the
    // rider is told and goes back to the destination step (a plain Back:
    // Home reopens the address screen on the destination with this route).
    // The same for a picked airport terminal that is not offered any more.
    if (_selection.dropoffTooClose || _selection.airportPointGone) {
      MoveraToast.show(
        context,
        _selection.dropoffTooClose
            ? context.l10n.dropoffTooClose
            : context.l10n.airportChooseTerminal,
      );
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
    // The method changed while these prices were on their way.
    if (_priceForMethod()) return;
    _sayOfferLostByMethod();
    _scheduleExpiryRequote();
    _scheduleBusyRequote();
    _openPreferredOnce();
  }

  Future<void> _loadCarIcons() async {
    try {
      final icons = await NearbyCarMarker.icons();
      final top = await NearbyCarMarker.top();
      if (mounted) {
        setState(() {
          _carIcons = icons;
          _carTopIcon = top;
        });
      }
    } catch (error) {
      AppLog.warning(
        'select_ride.car_icons_failed',
        extra: {'error': '$error'},
      );
    }
  }

  /// A new answer: redraw, and keep redrawing while the cars glide. A
  /// finger moving the sheet gets every frame: the cars wait and catch up
  /// when it lets go (each redraw re-applies every car marker in the
  /// browser, which is DOM work on top of the drag's own frame).
  void _onNearbyCars() {
    if (!mounted) return;
    // A finger down on the sheet counts from the touch (before the drag's
    // slop is passed), so no tick lands just before the sheet moves.
    if (!_sheetDragging && !_sheetFingerDown && !_mapParked) {
      _carTick.value++;
    }
    _glideTicker?.cancel();
    // Owner 2026-12-10 (map cars): about 30 redraws a second while a car
    // moves, turns or fades, so the motion is smooth (was 80 ms).
    _glideTicker = Timer.periodic(const Duration(milliseconds: 33), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_mapParked) {
        // G25: a parked (hidden) map gets no car redraws.
        timer.cancel();
        if (identical(_glideTicker, timer)) _glideTicker = null;
        return;
      }
      if (_sheetDragging || _sheetFingerDown) return;
      final still = !_nearby.gliding();
      _carTick.value++;
      if (still) {
        timer.cancel();
        if (identical(_glideTicker, timer)) _glideTicker = null;
      }
    });
  }

  Future<void> _loadWalletBalance() async {
    // L-WALLET-FIRST-SWITCH (owner 2026-12-19, "Make it work"; replaces Q6
    // "starts ON every time"): every ride starts from the Wallet tab's
    // saved "use Movera balance first" (`movera_wallet_first`, missing =
    // ON; a pref that cannot be read = OFF). It is read once, at ride
    // start; a later call (after a voucher) keeps the rider's switch. The
    // Payment sheet switch stays "this ride only" and never writes the
    // pref. Until the pref is read the ride uses no credit, so a Confirm
    // at once never takes it against an OFF.
    // While the rider owes, the wallet stays locked ON (J10).
    final firstLoad = _walletFirstPrefRead[this] == null;
    if (firstLoad) {
      _walletFirstPrefRead[this] = true;
      _selection.useWalletFirst = false;
    }
    try {
      final walletController = AppScope.instance.walletController;
      if (firstLoad) {
        var useFirst = false;
        try {
          useFirst = await walletController.loadUseWalletFirst();
        } catch (error) {
          // Not readable = OFF, as the Wallet tab shows it then (Fable
          // #834); only a MISSING pref is ON. The debt lock still wins.
          AppLog.warning(
            'select_ride.wallet_first_load_failed',
            extra: {'error': '$error'},
          );
        }
        if (!mounted) return;
        setState(() => _selection.useWalletFirst = useFirst);
      }
      // Q8: the balance of this trip's currency (one wallet per currency).
      final wallet = walletController.forCurrency(_selection.currency);
      final balance = await wallet.loadBalance();
      if (!mounted) return;
      setState(() {
        _selection.walletCurrency = wallet.currency;
        _selection.setWalletBalance(balance);
      });
    } catch (error) {
      AppLog.warning(
        'select_ride.wallet_load_failed',
        extra: {'error': '$error'},
      );
    }
  }
}

/// L-WALLET-FIRST-SWITCH: the Select Ride screens (one per ride) that read
/// the saved wallet-first pref (once, at the ride's start).
final Expando<bool> _walletFirstPrefRead = Expando<bool>(
  'select_ride.wallet_first_pref_read',
);
