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

  /// The pin left an airport (where there is no circle): the circle is
  /// centred on [at] and keeps [fare], the price asked there; null = that
  /// price is still on its way (the next quote fills it in).
  void _relockAt(LatLng at, SetPickupFare? fare) {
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
