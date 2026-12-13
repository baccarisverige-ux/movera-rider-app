import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';

/// Server-owned fare quote. The app displays it; it does not invent prices.
class RideQuote {
  const RideQuote({
    required this.id,
    required this.rideType,
    required this.totalMinor,
    required this.currency,
    required this.expiresAt,
    this.baseMinor = 0,
    this.distanceMinor = 0,
    this.timeMinor = 0,
    this.bookingFeeMinor = 0,
    this.surgeMinor = 0,
    this.discountMinor = 0,
    this.outstandingFeeMinor = 0,
    this.walletDebt,
    this.signedPayload,
    this.serverHeld = false,
    this.pickupAt,
    this.samePointWarning,
    this.tripSeconds,
    this.tripMeters,
    this.routePolyline,
    this.pickupEtaSeconds,
    this.availability,
    this.appliedDiscount,
    this.priceLock,
  });

  final String id;
  final String rideType;
  final int totalMinor;
  final String currency;
  final DateTime expiresAt;
  final int baseMinor;
  final int distanceMinor;
  final int timeMinor;
  final int bookingFeeMinor;
  final int surgeMinor;
  final int discountMinor;

  /// Live sweep 2026-11-02 M-1: an earlier unpaid fee (cancel or no-show)
  /// the server adds to this price (`fareLines.outstanding_fee`), shown as
  /// its own line so it is never hidden in the total.
  final int outstandingFeeMinor;

  /// J10 (contract v0.18.84 `Quote.walletDebt`, `debtModel.quoteInfo`,
  /// owner Q-S5-5): what the rider owes from earlier trips in the quote's
  /// currency, as the server sent it. Information only: it is NOT in
  /// [totalMinor] and not a fare line; it is added once, when the trip is
  /// paid. Null when the server sent none (a balance ≥ 0).
  final Money? walletDebt;
  final String? signedPayload;

  /// A contract `Quote` (openapi v0.5): the server stores it and binds the
  /// trip to it by [id] alone, so it carries no [signedPayload].
  final bool serverHeld;

  /// FIX JOB 7 (contract v0.18.30 `Quote.pickupAt`, owner Q8 "only for
  /// booked rides"): the pickup time of a booked ride; null on a live quote,
  /// which shows no pickup time.
  final DateTime? pickupAt;

  /// FIX JOB 7 (contract v0.18.30 `QuoteList.warnings`, owner Q9 "warn him
  /// but can accept booking"): pickup and drop-off are this close; the
  /// rider is warned and can still book ([bookable] does not change).
  final SamePointWarning? samePointWarning;

  /// v0.18.163 (contract.json#liveTraffic.quote / rider, owner 2026-11-25
  /// "Google trafic réel"): the trip time the server priced with (live
  /// traffic), shown instead of the app's own straight-line minutes. Null
  /// from an older server (then the app's estimate).
  final int? tripSeconds;

  /// v0.18.163 (contract.json#liveTraffic.quote): the road distance this
  /// price used, metres; null from an older server. Plan your ride step 5
  /// keeps it per place for the approximate km of its rows.
  final int? tripMeters;

  /// v0.18.167 (contract.json#googleRouteLine): the Google encoded polyline
  /// the server priced this quote on; only when its routeSource is google,
  /// else null (the map keeps the straight line and "Approximate route").
  final String? routePolyline;

  /// route-eta-2026-12-01 (owner: "N min" before booking from the nearest
  /// available driver, never a constant): the server's pickup time for this
  /// category; null when no driver is online or from an older server.
  final int? pickupEtaSeconds;

  /// v0.18.200 (contract.json#busyCategory, owner 2026-12-03 "Busy but still
  /// can book"): the server's word for this category right now; null from an
  /// older server (the row then looks as before).
  final QuoteAvailability? availability;

  /// PROMOTIONS a4 (contract 0.18.213 draft `Quote.appliedDiscount`): the
  /// one automatic discount the server applied (promotion or invite); null
  /// from an older server or when none applies.
  final AppliedDiscount? appliedDiscount;

  /// v0.18.222 PICKUP-LOCK (contract.json#pickupLock.priceLockShape): how
  /// the server priced a pin moved on the confirm sheet when the lock held
  /// (kept: the first price; lowered: the fresh, lower one); null = priced
  /// as today (no lock asked, outside the circle or price area, an older
  /// server).
  final PriceLock? priceLock;

  /// PROMOTIONS wire (0.18.213): with an [appliedDiscount] the server's
  /// `total` ([totalMinor]) stays the FULL price and the rider pays it less
  /// the discount. What that discount takes off, never more than the total;
  /// 0 without one.
  int get appliedOffMinor {
    final off = appliedDiscount?.amount.amountMinor ?? 0;
    if (off <= 0) return 0;
    return off > totalMinor ? totalMinor : off;
  }

  /// What the rider pays for this quote: [totalMinor] less the server's
  /// [appliedDiscount]; [totalMinor] itself without one (as before).
  int get payMinor => totalMinor - appliedOffMinor;

  /// The price before any discount. With an [appliedDiscount] that is the
  /// server's full `total`; without one it is the total plus the quote's
  /// own discount line ([discountMinor]), as before. Never both: the
  /// server's applied discount is the one discount shown.
  int get fullMinor =>
      appliedDiscount != null ? totalMinor : totalMinor + discountMinor;

  /// Busy = no free driver of the category now. A ride booked for later
  /// ([pickupAt] set) is never busy; `unknown` and null are not busy.
  bool get isBusy => availability == QuoteAvailability.busy && pickupAt == null;

  /// [pickupEtaSeconds] in whole minutes (at least 1), or null.
  int? get pickupMinutes {
    final seconds = pickupEtaSeconds;
    if (seconds == null) return null;
    return minutesOf(seconds);
  }

  /// Seconds to the shown whole minutes (at least 1), rounded up: the one
  /// rule for the quote's pickup minutes and the live pickup ETA's
  /// (v0.18.204 contract.json#livePickupEta, Fable step 4).
  static int minutesOf(int seconds) {
    final minutes = (seconds / 60).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  /// [tripSeconds] in whole minutes (at least 1), or null.
  int? get tripMinutes {
    final seconds = tripSeconds;
    if (seconds == null) return null;
    final minutes = (seconds / 60).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  /// Whether booking may send this quote: it has an id and either the
  /// server holds it ([serverHeld]) or it carries the mock's signature.
  bool get bookable =>
      id.trim().isNotEmpty &&
      (serverHeld || (signedPayload?.trim().isNotEmpty ?? false));

  /// rider-r4-32: [expiresAt] is server time, judged on the server clock.
  bool get expired => ServerClock.now().isAfter(expiresAt);
}

/// v0.18.222 `Quote.priceLock { rootQuoteId, meters, maxMeters, result }`.
class PriceLock {
  const PriceLock({
    required this.rootQuoteId,
    required this.meters,
    required this.maxMeters,
    required this.result,
  });

  final String rootQuoteId;

  /// Straight-line distance from the first priced pickup, whole metres.
  final int meters;

  /// The radius that applied (the first price's pricing document).
  final int maxMeters;
  final PriceLockResult result;

  /// The wire object, or null when absent or not understood.
  static PriceLock? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final root = raw['rootQuoteId'];
    final meters = raw['meters'];
    final maxMeters = raw['maxMeters'];
    final result = PriceLockResult.fromWire(raw['result']);
    if (root is! String ||
        root.trim().isEmpty ||
        meters is! num ||
        maxMeters is! num ||
        result == null) {
      return null;
    }
    return PriceLock(
      rootQuoteId: root.trim(),
      meters: meters.round(),
      maxMeters: maxMeters.round(),
      result: result,
    );
  }
}

/// `PriceLock.result`: kept (the first price stays) | lowered (the fresh
/// price is lower and is given).
enum PriceLockResult {
  kept,
  lowered;

  static PriceLockResult? fromWire(Object? raw) => switch (raw) {
    'kept' => PriceLockResult.kept,
    'lowered' => PriceLockResult.lowered,
    _ => null,
  };
}

/// `QuoteWarning { reason: same_pickup_dropoff, meters, limitMeters }`.
class SamePointWarning {
  const SamePointWarning({required this.meters, required this.limitMeters});

  final int meters;
  final int limitMeters;

  /// The warning in a `QuoteList`, or null when it has none.
  static SamePointWarning? fromQuoteList(Object? warnings) {
    if (warnings is! List) return null;
    for (final item in warnings) {
      if (item is Map &&
          item['reason'] == 'same_pickup_dropoff' &&
          item['meters'] is num &&
          item['limitMeters'] is num) {
        return SamePointWarning(
          meters: (item['meters'] as num).round(),
          limitMeters: (item['limitMeters'] as num).round(),
        );
      }
    }
    return null;
  }
}

/// v0.18.200 `Quote.availability` (contract.json#busyCategory).
enum QuoteAvailability {
  available,
  busy,
  unknown;

  /// The wire word, or null for an absent or unknown one (older server).
  static QuoteAvailability? fromWire(Object? raw) => switch (raw) {
    'available' => QuoteAvailability.available,
    'busy' => QuoteAvailability.busy,
    'unknown' => QuoteAvailability.unknown,
    _ => null,
  };
}
