import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/raise_limit.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';

/// What a server trip says about its price and its car class: the ONE road
/// from a trip (the answer of a command, a trip read, a live event) to what
/// the search page, the ride page and the saved ride show. Nothing is worked
/// out here beyond reading the server's own fields.
class TripPrice {
  const TripPrice._({
    required this.fare,
    required this.holdsWaiting,
    this.tripId,
    this.version,
    this.categoryId,
    this.bookedFareMinor,
    this.maxOfferMinor,
    this.quoteId,
    this.discountMinor,
    this.cardOffMinor = 0,
    this.walletMinor,
    this.moveraCredit,
    this.payInCar,
  });

  /// A ride booked ahead, as its reservation says it ([categoryId] and the
  /// wallet part stay the page's own).
  const TripPrice.ofBooking({
    required this.fare,
    required int this.discountMinor,
    required this.cardOffMinor,
  }) : holdsWaiting = false,
       tripId = null,
       version = null,
       categoryId = null,
       bookedFareMinor = null,
       maxOfferMinor = null,
       quoteId = null,
       walletMinor = null,
       moveraCredit = null,
       payInCar = null;

  final String? tripId;

  /// `TripProjection.version`; null when the trip does not say.
  final int? version;

  /// The server's full fare.
  final Money fare;

  /// The fare has a `waiting` line: paid waiting is in it. Before boarding
  /// only after staff corrected the waiting (owner Q5, v0.18.7: until then
  /// the waiting has its own counter and is not in the price shown).
  final bool holdsWaiting;

  /// The car class the trip has now (an upgrade changes it).
  final String? categoryId;

  /// What the raise limit counts from, and an older server's own limit.
  final int? bookedFareMinor;
  final int? maxOfferMinor;
  final String? quoteId;

  /// The Movera-paid discount line. Null when the trip names no fare lines
  /// (not known; 0 = it has none).
  final int? discountMinor;

  /// [TripDiscount.cardOffOf].
  final int cardOffMinor;

  /// The part the Movera wallet pays (`walletApplied`; the stand-in's
  /// `walletAmountMinor`). Null when not known.
  final int? walletMinor;
  final Money? moveraCredit;

  /// The trip's own `cashToCollect`.
  final Money? payInCar;

  /// Reads [trip] (a `TripProjection`, or the stand-in's older shapes).
  /// Null without a fare, or with one in another currency than [currency].
  static TripPrice? read(Map<dynamic, dynamic> trip, {String? currency}) {
    final fare = fareOf(trip, currency: currency);
    if (fare == null || (currency != null && fare.currency != currency)) {
      return null;
    }
    final lines = trip['fareLines'];
    final quote = trip['quote'];
    final category = _string(trip['categoryId']);
    return TripPrice._(
      tripId: _string(trip['tripId'] ?? trip['id'] ?? trip['rideId']),
      version: _int(trip['version']),
      fare: fare,
      holdsWaiting:
          lines is List &&
          lines.any((line) => line is Map && line['code'] == 'waiting'),
      categoryId: category == null ? null : CategoryIds.canonical(category),
      bookedFareMinor: RaiseLimit.bookedFareMinorOf(trip, fare.currency),
      maxOfferMinor: switch (_int(trip['maxOfferMinor'])) {
        final int limit when limit > 0 => limit,
        _ => null,
      },
      quoteId: quote is Map ? _string(quote['quoteId']) : null,
      discountMinor: lines is List
          ? TripDiscount.minorOf(
              trip,
              currency: fare.currency,
              fareMinor: fare.amountMinor,
            )
          : null,
      cardOffMinor: TripDiscount.cardOffOf(trip),
      walletMinor: walletMinorOf(trip, currency: fare.currency),
      moveraCredit: Money.fromWire(trip['moveraCredit']),
      payInCar: Money.fromWire(trip['cashToCollect']),
    );
  }

  /// The price a live [event] carries; null when it has none.
  static TripPrice? ofEvent(RideRealtimeEvent event, {String? currency}) {
    final payload = event.payload;
    if (payload[tripPriceKey] case final TripPrice booking) return booking;
    return read({
      for (final field in tripPriceFields) field: payload[field],
      if (payload[cardPriceKey] case final Map<dynamic, dynamic> card) ...card,
      if (payload[tripPriceKey] case final Map<dynamic, dynamic> trip) ...trip,
      moveraCreditKey: payload[moveraCreditKey],
      'cashToCollect': payload[tripCashToCollectKey],
      'tripId': event.tripId,
      'version': event.version,
    }, currency: currency);
  }

  /// The trip's fare with its currency (Q7: the pickup's zone): `fare:
  /// Money` first, then `totalMinor` + `currency`, then a `total` Money,
  /// then the legacy whole-unit `price` in the flat `currency` ([currency],
  /// else kronor, when absent).
  static Money? fareOf(Map<dynamic, dynamic> trip, {String? currency}) {
    final fare = Money.fromWire(trip['fare']);
    if (fare != null) return fare;
    final minor = Money.tryMinor(trip['totalMinor'], trip['currency']);
    if (minor != null) return minor;
    final total = Money.fromWire(trip['total']);
    if (total != null) return total;
    final legacy = trip['price'] ?? trip['bookedPrice'];
    if (legacy is! num || !legacy.isFinite) return null;
    return Money.fromLegacyMajor(
      legacy,
      Money.normalizeCurrency(trip['currency']) ??
          currency ??
          Money.defaultCurrency,
    );
  }

  /// The wallet part of [trip]. A whole trip (it names its fare lines)
  /// without the field pays nothing from the wallet; else null, not known.
  static int? walletMinorOf(
    Map<dynamic, dynamic> trip, {
    required String currency,
  }) {
    final applied = Money.fromWire(trip['walletApplied']);
    if (applied != null) {
      return applied.currency == currency ? applied.amountMinor : null;
    }
    return _int(trip['walletAmountMinor']) ??
        (trip['fareLines'] is List ? 0 : null);
  }

  /// The name of [categoryId] as the app shows it: the catalog, then the
  /// built-in one, then the id.
  static String categoryName(String categoryId) {
    String? label;
    try {
      label = AppScope.instance.catalog.labelOf(categoryId);
    } catch (_) {
      // No catalog (an isolated test): the built-in one below.
    }
    return label ?? builtInCategoryName(categoryId) ?? categoryId;
  }

  /// The built-in catalog's name for [categoryId], or null.
  static String? builtInCategoryName(String categoryId) {
    for (final item in RideSelectionRepository.builtInRides) {
      if (CategoryIds.canonical(item.id) == categoryId) return item.name;
    }
    return null;
  }

  /// Whether this fare is a price to show while the ride is at [status]:
  /// before boarding never one with the waiting in it (owner Q5), and never
  /// what an ended trip was left with.
  bool shownAt(RideStatus status) {
    if (beforeBoarding(status)) return !holdsWaiting;
    return !status.isTerminal;
  }

  /// Searching, or a driver on the way or at the pickup. A driver's drop is
  /// back to the search.
  static bool beforeBoarding(RideStatus status) =>
      status.isSearching ||
      status == RideStatus.cancelledByDriver ||
      status == RideStatus.driverAssigned ||
      status == RideStatus.driverArriving ||
      status == RideStatus.driverWaiting;

  /// [ride] with this price, class and amounts. What the trip does not say
  /// stays as it was; a price in another currency changes nothing.
  /// [discountMinor]: the discount read for a trip without fare lines.
  RideSnapshot onto(RideSnapshot ride, {int? discountMinor}) {
    if (fare.currency != ride.currency) return ride;
    final category = categoryId;
    return ride.copyWith(
      price: fare.major,
      categoryId: category,
      rideType: category == null || category == ride.categoryId
          ? null
          : categoryName(category),
      bookedFareMinor: bookedFareMinor,
      maxOfferMinor: maxOfferMinor,
      quoteId: quoteId,
      moveraDiscountMinor: this.discountMinor ?? discountMinor,
      cardOffMinor: cardOffMinor,
      walletAmountMinor: walletMinor,
    );
  }

  /// Whether [a] and [b] show the same price, class and amounts.
  static bool same(RideSnapshot a, RideSnapshot b) =>
      a.price == b.price &&
      a.categoryId == b.categoryId &&
      a.rideType == b.rideType &&
      a.bookedFareMinor == b.bookedFareMinor &&
      a.maxOfferMinor == b.maxOfferMinor &&
      a.quoteId == b.quoteId &&
      a.moveraDiscountMinor == b.moveraDiscountMinor &&
      a.cardOffMinor == b.cardOffMinor &&
      a.walletAmountMinor == b.walletAmountMinor;

  static String? _string(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static int? _int(Object? raw) => raw is int
      ? raw
      : raw is num
      ? raw.round()
      : raw is String
      ? int.tryParse(raw)
      : null;
}
