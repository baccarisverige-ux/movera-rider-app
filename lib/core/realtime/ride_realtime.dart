import 'package:movera_rider/core/contracts/search_step.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/trip_eta.dart';
import 'package:movera_rider/core/contracts/trip_terms.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';

enum RideRealtimeSignal { driverArrived, riderOnTheWay }

/// Payload key and value of a back-to-searching event an admin caused
/// (Q13): the rider is not told "driver cancelled".
const String reassignedByKey = 'reassignedBy';
const String reassignedByAdmin = 'admin';

/// True when the server itself said the driver cancelled: its own event was
/// `driver_cancelled`, or the projection names him. A drop worked out from a
/// plain read does not know who gave the ride back.
const String driverCancelSaidKey = 'driverCancelSaid';

/// Payload key: the driver left the trip, but nothing says who did it (a
/// plain read, no `driver_cancelled` event). The rider gets neutral words.
const String driverChangeUnsureKey = 'driverChangeUnsure';

/// Payload keys of the projection's `acceptedAt` (Q12) and
/// `waiting.arrivedAt` (Q42), as wire timestamps.
const String acceptedAtKey = 'acceptedAt';

/// N9: the projection's `fare` (Money) on a realtime event.
const String fareKey = 'fare';

/// What the trip says about its price and its car class, as the server sent
/// it: read by `TripPrice` only.
const String tripPriceKey = 'tripPrice';
const List<String> tripPriceFields = [
  'fare',
  'fareLines',
  'categoryId',
  'quote',
  'maxOfferMinor',
  'walletApplied',
  'walletAmountMinor',
  'walletPaid',
  'cardPart',
  'paymentMethod',
  'appPaymentMethod',
  'total',
];

/// Plan job 3: the projection's own fields that say what the card pays
/// (`TripDiscount.cardOffOf` reads them), only when it has a `cardPart`.
const String cardPriceKey = 'cardPrice';
const Set<String> cardPriceFields = {
  'fare',
  'fareLines',
  'cardPart',
  'walletPaid',
  'walletApplied',
  'paymentMethod',
  'appPaymentMethod',
};

/// G33 (contract v0.18.78 `finish.payInCarLine`): the projection's
/// `finish.cashToCollect` (Money, what the rider pays the driver in the car)
/// and whether `finish.endedEarly` is true, on a realtime event.
const String cashToCollectKey = 'cashToCollect';
const String finishedEarlyKey = 'finishedEarly';

/// Lane B job 1 (contract 0.18.209 `TripProjection.moveraCredit`): the
/// discount Movera pays the driver on this pay-in-car trip (Money).
const String moveraCreditKey = 'moveraCredit';

/// Lane B job 1 (contract 0.18.209 `moveraCredit.order`, owner D4): the
/// projection's own `cashToCollect` while the trip runs (not the `finish`
/// one): what the rider pays in the car after the wallet part and Movera's
/// credit, as the server worked it out.
const String tripCashToCollectKey = 'tripCashToCollect';
const String waitingArrivedAtKey = 'waitingArrivedAt';

/// How the ride is paid now (`TripProjection.paymentMethod`,
/// `paymentMethodId`, `appPaymentMethod`): another phone may change it.
const String ridePaymentKey = 'ridePayment';

/// rider-r4-13: the projection's `waiting.freeUntil` (when the waiting fee
/// starts) and `waiting.noShowAt` (when the driver may report a no-show).
const String waitingFreeUntilKey = 'waitingFreeUntil';

/// Fix job 5 (v0.18.33, owner Q3 + Q5): `TripProjection.chain` of a trip a
/// driver on a trip took next.
const String chainKey = 'chain';
const String waitingNoShowAtKey = 'waitingNoShowAt';

/// v0.18.93 (`contract.json#autoArrive`, job C9): the projection's
/// `waiting.away.since` — the server stopped the waiting clock there while
/// the driver is away from the pickup.
const String waitingAwaySinceKey = 'waitingAwaySince';

/// v0.18.108 (`contract.json#autoArrive.stops`, job C9b): true while the
/// open middle stop (arrivedAt, no leftAt) carries `stops[i].away` — the
/// server stopped the stop wait while the driver is away from the stop.
const String stopAwayKey = 'stopAway';

/// v0.18.51 §73: `TripProjection.waiting.waitFrom`, and a booked ride's
/// `scheduledAt` (the fallback when the server does not send waitFrom).
const String waitingWaitFromKey = 'waitingWaitFrom';
const String bookedPickupAtKey = 'bookedPickupAt';

/// v0.18.7 (`pickupWaiting`): the server ETA (`TripProjection.eta` or a
/// `location` event's `eta`), the trip's `terms`, the waiting cost so far
/// while the driver waits, the `cancellation` (fee + feeKind) and the
/// projection's `pickup` (a `pickup_moved` event).
const String etaKey = 'eta';
const String termsKey = 'terms';

/// v0.18.92 (BQ-M22): `TripProjection.cancelPreview`, what a cancel costs
/// now and from `freeUntil` on (the server's numbers).
const String cancelPreviewKey = 'cancelPreview';

/// Set on an event built from a whole `TripProjection` (not a location
/// tick): its missing fields mean "none now".
const String wholeProjectionKey = 'wholeProjection';
const String waitingChargedSoFarKey = 'waitingChargedSoFar';
const String waitingChargedSecondsNowKey = 'waitingChargedSecondsNow';
const String cancellationKey = 'cancellation';
const String pickupKey = 'pickup';

/// v0.18.8 (`arrivedWaiting`): the rider PIN (`pinRequired`, `pickupPin`,
/// `pinVerified`) and the waiting island messages (`waiting.alerts`).
const String pinRequiredKey = 'pinRequired';
const String pickupPinKey = 'pickupPin';
const String pinVerifiedKey = 'pinVerified';
const String waitingAlertsKey = 'waitingAlerts';

/// v0.18.9 (`onTrip`): the server's ride check and the route change.
const String rideCheckKey = 'rideCheck';
const String routeChangeKey = 'routeChange';

/// v0.18.13 (`pickupWaiting.headingCheck`): the smart late rule.
const String headingCheckKey = 'headingCheck';

/// v0.5.1 (`dispatch.searchStep`): the admin's latest search step.
const String searchStepKey = 'searchStep';

/// `arrivedWaiting.alerts.kinds`.
const String alertPaidWaitingStarted = 'paid_waiting_started';
const String alertNoShowPossible = 'no_show_possible';

class RideRealtimeEvent {
  RideRealtimeEvent({
    String? rideId,
    String? tripId,
    required this.status,
    required this.sequence,
    DateTime? at,
    DateTime? occurredAt,
    String? eventId,
    this.version,
    this.serverTime,
    this.payload = const <String, Object?>{},
    this.driver,
    this.latitude,
    this.longitude,
    this.etaSeconds,
    this.locationAt,
    this.signal,
    this.message,
    RealtimeKind? kind,
  }) : rideId = (tripId ?? rideId)!,
       _kind = kind,
       // ARCH-11: client-side stamps are UTC like server ones.
       at = occurredAt ?? at ?? WireTime.now(),
       eventId = eventId ?? '${tripId ?? rideId}:$sequence:${status.name}';

  /// Backwards-compatible Rider identifier. New platform code should use
  /// [tripId] so Rider, Driver and Admin speak the same contract.
  final String rideId;

  String get tripId => rideId;

  final String eventId;
  final RideStatus status;

  /// Monotonic transport ordering for this trip stream.
  final int sequence;

  /// Optional persisted backend aggregate version.
  final int? version;

  /// Backwards-compatible local occurrence time.
  final DateTime at;

  DateTime get occurredAt => at;

  /// Server clock when the event was committed, when available.
  final DateTime? serverTime;

  /// Extensible contract payload for backend-authored event metadata.
  final Map<String, Object?> payload;

  final MatchedDriver? driver;
  final double? latitude;
  final double? longitude;
  final int? etaSeconds;
  final DateTime? locationAt;
  final RideRealtimeSignal? signal;
  final String? message;
  final RealtimeKind? _kind;

  /// Q13: an admin moved the trip back to searching (not a driver cancel).
  bool get isAdminReassign => payload[reassignedByKey] == reassignedByAdmin;

  /// Whether the rider may read that their driver cancelled. From the server
  /// only when it said so itself; the demo feed (no whole projection) speaks
  /// for itself.
  bool get toldAsDriverCancel =>
      !isAdminReassign &&
      !isDriverChangeUnsure &&
      kind == RealtimeKind.driverCancelled &&
      (payload[wholeProjectionKey] != true ||
          payload[driverCancelSaidKey] == true);

  /// L-CANCELLED-BY-WHO: the driver left and nothing names who did it.
  bool get isDriverChangeUnsure => payload[driverChangeUnsureKey] == true;

  /// N9: the trip's `fare` as the projection carried it with this event
  /// (the server's final fare once the trip ends). Null when absent.
  Money? get fare => Money.fromWire(payload[fareKey]);

  /// G33: the projection's `finish.cashToCollect` with this event (the
  /// driver's collected cashDue once the trip is completed). Null when the
  /// projection has no `finish`.
  Money? get cashToCollect => Money.fromWire(payload[cashToCollectKey]);

  /// G33: the projection's `finish.endedEarly` (a trip ended early keeps
  /// only "You pay", no pay-in-car line).
  bool get finishedEarly => payload[finishedEarlyKey] == true;

  /// Lane B job 1: the projection's `moveraCredit` with this event (fixed
  /// when the trip starts; the weekly cap may have lowered it, owner D6).
  /// Null when absent (no credit, older server).
  Money? get moveraCredit => Money.fromWire(payload[moveraCreditKey]);

  /// Lane B job 1: the projection's own `cashToCollect` with this event
  /// (the server's pay-in-car amount while the trip runs). Null when the
  /// projection does not carry it.
  Money? get tripCashToCollect => Money.fromWire(payload[tripCashToCollectKey]);

  /// The projection's payment fields with this event ([ridePaymentKey]);
  /// null when it carries none.
  Map<Object?, Object?>? get ridePayment {
    final raw = payload[ridePaymentKey];
    return raw is Map ? raw : null;
  }

  /// When the driver accepted, as the server stamped it (Q12); null when
  /// the projection does not say.
  DateTime? get acceptedAt => WireTime.tryParse(payload[acceptedAtKey]);

  /// When the driver's waiting clock started at the pickup (Q42).
  DateTime? get waitingArrivedAt =>
      WireTime.tryParse(payload[waitingArrivedAtKey]);

  /// Owner Q3 + Q5: the trip waits behind the driver's current trip (cancel
  /// free), or, once started, may be cancelled free from [chainFreeCancelAt].
  bool get chainQueued => (payload[chainKey] as Map?)?['queued'] == true;
  DateTime? get chainFreeCancelAt =>
      WireTime.tryParse((payload[chainKey] as Map?)?['freeCancelAt']);

  /// When the free wait ends and the waiting fee starts (Q41/Q42).
  DateTime? get waitingFreeUntil =>
      WireTime.tryParse(payload[waitingFreeUntilKey]);

  /// From when the driver may report the rider as a no-show (Q41).
  DateTime? get waitingNoShowAt =>
      WireTime.tryParse(payload[waitingNoShowAtKey]);

  /// v0.18.93: the waiting clock stands still from here (driver away).
  DateTime? get waitingAwaySince =>
      WireTime.tryParse(payload[waitingAwaySinceKey]);

  /// v0.18.108 (job C9b): the stop wait stands still (driver away from the
  /// open stop).
  bool get stopAway => payload[stopAwayKey] == true;

  /// v0.18.51 §73: when the waiting clock runs from (a booked ride: the
  /// later of the driver's Arrived and the pickup time).
  DateTime? get waitingWaitFrom =>
      WireTime.tryParse(payload[waitingWaitFromKey]);

  /// A booked ride's pickup time (`scheduledAt`); null for a live ride.
  DateTime? get bookedPickupAt => WireTime.tryParse(payload[bookedPickupAtKey]);

  /// v0.18.7 (Q4): the server's road-route ETA, when the event carries one.
  TripEta? get eta => TripEta.fromWire(payload[etaKey]);

  /// v0.18.7: the rules this trip is charged by, when the projection says.
  TripTerms? get terms => TripTerms.fromWire(payload[termsKey]);

  /// v0.18.92 (BQ-M22): the server's cancel preview; null when the
  /// projection has none (searching, ended, no rule, an older server).
  CancelPreview? get cancelPreview =>
      CancelPreview.fromWire(payload[cancelPreviewKey]);

  /// v0.18.9: the server's "Is everything OK?" for this trip, if any.
  TripRideCheck? get rideCheck => TripRideCheck.fromWire(payload[rideCheckKey]);

  /// v0.18.9: the rider's route change and the driver's answer, if any.
  TripRouteChange? get routeChange =>
      TripRouteChange.fromWire(payload[routeChangeKey]);

  /// v0.18.236: the question about a longer ride and its answer, if any.
  TripLongRide? get longRide => TripLongRide.fromWire(payload[longRideKey]);

  /// v0.18.13 `TripProjection.headingCheck.freeCancel`: a rider cancel now
  /// costs nothing because the driver is not heading to the pickup (the
  /// server's waiver). Null when the projection does not say.
  bool? get headingFreeCancel {
    final check = payload[headingCheckKey];
    if (check is! Map) return null;
    final free = check['freeCancel'];
    return free is bool ? free : null;
  }

  /// The admin's search step that fired last (deep-fix 2026-11-02).
  TripSearchStep? get searchStep =>
      TripSearchStep.fromWire(payload[searchStepKey]);

  /// v0.18.7 (Q5): the waiting cost so far while the driver waits.
  Money? get waitingChargedSoFar =>
      Money.fromWire(payload[waitingChargedSoFarKey]);

  /// v0.18.7 (Q5): the paid waiting seconds so far while the driver waits.
  int? get waitingChargedSecondsNow {
    final raw = payload[waitingChargedSecondsNowKey];
    return raw is num && raw >= 0 ? raw.round() : null;
  }

  /// v0.18.7 (Q2/Q6): the cancel fee and which rule set it, once the trip
  /// is cancelled; null while the projection carries no `cancellation`.
  RiderCancelOutcomeFee? get cancellation =>
      RiderCancelOutcomeFee.fromProjection({
        'cancellation': payload[cancellationKey],
      });

  /// v0.18.8: whether this trip needs the rider PIN before Start; null when
  /// the projection does not say.
  bool? get pinRequired {
    final raw = payload[pinRequiredKey];
    return raw is bool ? raw : null;
  }

  /// v0.18.8: the 4-digit rider PIN (rider view only), when carried.
  String? get pickupPin {
    final raw = payload[pickupPinKey];
    return raw is String && RegExp(r'^\d{4}$').hasMatch(raw) ? raw : null;
  }

  /// v0.18.8: the driver entered the right PIN; null when not said.
  bool? get pinVerified {
    final raw = payload[pinVerifiedKey];
    return raw is bool ? raw : null;
  }

  /// v0.18.8: the kinds in `waiting.alerts` (known kinds only).
  Set<String> get waitingAlerts {
    final raw = payload[waitingAlertsKey];
    if (raw is! List) return const {};
    return {
      for (final alert in raw)
        if (alert is Map &&
            (alert['kind'] == alertPaidWaitingStarted ||
                alert['kind'] == alertNoShowPossible))
          alert['kind'] as String,
    };
  }

  /// When the server sent each of [waitingAlerts] (`alerts[].at`).
  Map<String, DateTime?> get waitingAlertTimes {
    final raw = payload[waitingAlertsKey];
    if (raw is! List) return const {};
    final known = waitingAlerts;
    return {
      for (final alert in raw)
        if (alert is Map && known.contains(alert['kind']))
          alert['kind'] as String: DateTime.tryParse('${alert['at']}'),
    };
  }

  /// v0.18.7 (item 4): the projection's pickup (address and point), when
  /// the event carries it (a `pickup_moved` event always does).
  ({String address, double lat, double lng})? get pickup {
    final raw = payload[pickupKey];
    if (raw is! Map) return null;
    final lat = raw['lat'];
    final lng = raw['lng'];
    if (lat is! num || lng is! num) return null;
    final address = raw['address'];
    return (
      address: address is String ? address.trim() : '',
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
  }

  /// The contract event kind (`contract.json#realtime.kinds`). The server
  /// says it; for a transport that does not, it follows from the event.
  RealtimeKind get kind =>
      _kind ??
      RealtimeKindWire.parse(payload['kind']) ??
      switch (signal) {
        RideRealtimeSignal.driverArrived => RealtimeKind.driverArrived,
        RideRealtimeSignal.riderOnTheWay => RealtimeKind.riderOnTheWay,
        null => switch (status) {
          RideStatus.paymentProcessing ||
          RideStatus.paymentFinalized ||
          RideStatus.paymentFailed => RealtimeKind.paymentUpdated,
          RideStatus.ratingPending ||
          RideStatus.closed => RealtimeKind.ratingUpdated,
          RideStatus.cancelledByRider => RealtimeKind.riderCancelled,
          RideStatus.cancelledByDriver => RealtimeKind.driverCancelled,
          _ => RealtimeKind.tripProjection,
        },
      };

  bool isNewerThan(RideRealtimeEvent other) {
    if (tripId != other.tripId) return true;
    final thisVersion = version;
    final otherVersion = other.version;
    if (thisVersion != null && otherVersion != null) {
      return thisVersion > otherVersion;
    }
    return sequence > other.sequence;
  }
}

abstract class RideRealtime {
  /// Whether this transport has an authoritative rider -> driver signal path.
  /// Surfaces must not claim a signal was sent when the transport cannot send it.
  bool get supportsRiderSignals => true;

  Stream<RideRealtimeEvent> subscribe(String rideId);
  Future<void> reconnectAndResync(String rideId);
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  });
  void unsubscribe();
  void cancelRide();

  /// Search again for the same ride after its driver dropped it before pickup.
  ///
  /// The rider keeps their ride, pickup, destination and price; only the driver
  /// changes. Implementations that cannot re-dispatch may no-op.
  void researchAfterDriverCancel() {}

  void dispose();
}
