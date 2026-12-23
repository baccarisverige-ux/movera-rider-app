part of 'set_pickup_page.dart';

/// PICKUP-CIRCLE-300 (owner FINAL 2026-12-14: "The circle must stay around
/// the first location"): the circle never re-centres on a pin re-quote.
extension _SetPickupLock on _SetPickupPageState {
  /// The pin rests back inside the FIRST circle (call inside setState): the
  /// first quote's price shows again and books (while it is valid; the
  /// booking prices the pin again once it has expired). A re-quote still
  /// running for a pin outside is dropped.
  void _keepLockFare() {
    _requoteGeneration += 1;
    _requoting = false;
    _requoteFailed = false;
    _fare = _lockFare;
  }

  /// [_address] was just found for [at] (call inside setState).
  void _noteAddressAt(LatLng at) {
    _addressOutside = !_insideCircle(at);
    if (!_addressOutside) _circleAddress = _address;
  }

  /// The pin rests back inside the circle (call inside setState): the text
  /// is the circle's again, as its price is. A street looked up outside must
  /// not go with a pickup inside (owner's iPhone, 2026-12-23). True: the
  /// circle's address is not known, so it is asked.
  bool _backToCircleAddress() {
    if (!_addressOutside && !_addressIsStale) return false;
    final own = _circleAddress;
    if (own == null) {
      // Also while a lookup runs: it is for a place the pin has left.
      _addressIsStale = true;
      return true;
    }
    _selectedSpot = null;
    _spotStreet = pickupSpotStreet(own);
    _address = own;
    _addressIsStale = false;
    _addressOutside = false;
    // A lookup still running for the point outside must not replace it.
    _resolveGeneration += 1;
    _resolving = false;
    return false;
  }

  /// A spot inside the circle, chosen while the pin stands outside, when no
  /// street is known for the circle (opened without one, left before it
  /// was looked up): the spot's own street is asked, so it is never named
  /// with the street outside (supervisor on rider #915). Without an answer
  /// it is named as a dropped pin.
  Future<void> _streetForSpotInCircle(PickupSpot spot) async {
    if (_circleAddress != null ||
        !_addressOutside ||
        !_insideCircle(spot.position)) {
      return;
    }
    final found = await _pickup.reverse(spot.position);
    if (!mounted) return;
    final known = !isUnusablePickupLabel(found);
    final street = known
        ? found!.trim()
        : droppedPinPickupAddress(spot.position);
    if (known) _circleAddress = street;
    _spotStreet = pickupSpotStreet(street);
    _addressOutside = false;
  }

  /// A spot inside the circle, chosen while the pin stands outside: it is
  /// named with the circle's street, not with the one outside.
  void _spotBackInCircle(PickupSpot spot) {
    final own = _circleAddress;
    if (own == null || !_addressOutside || !_insideCircle(spot.position)) {
      return;
    }
    _spotStreet = pickupSpotStreet(own);
    _addressOutside = false;
  }

  /// The pin left an airport (where there is no circle): the circle is
  /// centred on [at] and keeps [fare], the price asked there; null = that
  /// price is still on its way (the next quote fills it in).
  void _relockAt(LatLng at, SetPickupFare? fare) {
    if (at != _lockCenter) {
      final known = !_addressIsStale && !_isAwayFrom(at, _center);
      _circleAddress = known ? _address : null;
      _addressOutside = false;
    }
    _lockCenter = at;
    if (fare == null) {
      _relockOnQuote = true;
      return;
    }
    _lockFare = fare;
    _relockOnQuote = false;
    _lockPriceDue = false;
  }
}

/// Refuses every back gesture while Set pickup is held (see
/// [SetPickupPage.onHeldConfirm]); the caller closes the page itself.
class _HeldPopEntry extends PopEntry<Object?> {
  final ValueNotifier<bool> _canPop = ValueNotifier<bool>(false);

  @override
  ValueListenable<bool> get canPopNotifier => _canPop;

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {}

  void dispose() => _canPop.dispose();
}
