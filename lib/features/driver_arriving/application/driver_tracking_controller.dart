import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/trip_eta.dart';
import 'package:movera_rider/core/contracts/trip_terms.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/data/trip_price.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

class DriverTrackingController {
  DriverTrackingController({
    RideRealtime? realtime,
    required this.pickupLat,
    required this.pickupLng,
    this.destinationLat,
    this.destinationLng,
    this.persistRideSnapshot = true,
    RideSession? ride,
  }) : _realtime = realtime ?? AppScope.instance.rideRealtime,
       _ride = ride;

  final RideRealtime _realtime;
  final RideSession? _ride;
  final bool persistRideSnapshot;

  /// Route ends; updated when the rider changes the route mid-ride so the
  /// next fix measures the distance to the new place.
  double pickupLat;
  double pickupLng;
  double? destinationLat;
  double? destinationLng;
  StreamSubscription<RideRealtimeEvent>? _sub;
  Timer? _staleCheck;

  /// Review round 2: the 1 s countdown of the server ETA between events.
  Timer? _countdown;
  MatchedDriver? driver;
  DriverEta? eta;
  RideStatus status = RideStatus.driverAssigned;
  RideRealtimeSignal? lastSignal;
  String? signalMessage;

  /// N9: the trip's fare as the last accepted projection carried it (the
  /// server's final fare once the trip ends). Null until the wire says.
  Money? fare;

  /// Plan job 3: what the promotion takes off [fare] on a card ride, from
  /// the same projection ([TripDiscount.cardOffOf]). Null until the wire
  /// says a fare.
  int? cardOffMinor;

  /// Before boarding: the server's fare, and its Movera discount, of the
  /// newest trip without the waiting in it (`TripPrice.shownAt`); null until
  /// one came. The waiting has its own counter until then (owner Q5).
  Money? fareBeforeBoarding;
  int? discountBeforeBoarding;

  /// The trip's car class and wallet part, as the newest trip says them.
  String? categoryId;
  int? walletMinor;

  /// [categoryId]'s name as the app shows it.
  String? get categoryName => switch (categoryId) {
    final String id => TripPrice.categoryName(id),
    null => null,
  };

  /// The newest trip version whose price was taken.
  int? _priceVersion;

  /// Its price is not in the saved ride yet.
  TripPrice? _unsavedPrice;

  /// G33: the projection's `finish.cashToCollect` (what the rider pays the
  /// driver in the car), and whether `finish.endedEarly` was set.
  Money? cashToCollect;
  bool finishedEarly = false;

  /// Lane B job 1 (contract 0.18.209 `TripProjection.moveraCredit`): the
  /// part of the fare Movera pays the driver, as the last whole projection
  /// said. Owner D6 (weekly cap): the server may lower it or leave it out,
  /// so a whole projection without it clears it (the rider then pays more
  /// in the car).
  Money? moveraCredit;

  /// Lane B job 1 (owner D4, wallet first): the projection's own
  /// `cashToCollect` while the trip runs, the server's pay-in-car amount.
  /// Null when the last whole projection did not carry it.
  Money? payInCar;

  /// Q12: when the driver accepted, from the projection's `acceptedAt`.
  /// Null when the server has not said (the caller falls back to when it
  /// first saw the driver).
  DateTime? acceptedAt;

  /// Q42: when the driver's waiting clock started: the projection's
  /// `waiting.arrivedAt`, else when this app first saw the driver waiting.
  DateTime? waitingSince;

  /// rider-r4-13: the projection's `waiting.freeUntil` and
  /// `waiting.noShowAt`, on the device clock; null when the server has not
  /// said (the zone's free-wait minutes from [waitingSince] apply then).
  /// v0.18.93 (`contract.json#autoArrive`, job C9): the server stopped the
  /// waiting clock here while the driver is away from the pickup; null
  /// while it runs.
  DateTime? waitingAwaySince;

  /// v0.18.108 (`contract.json#autoArrive.stops`, job C9b): the server
  /// stopped the wait at the open middle stop (the driver is away from
  /// it); false when back. Time only, never an amount.
  bool stopAway = false;
  DateTime? waitingFreeUntil;

  /// Fix job 5 (v0.18.33, owner Q3 + Q5): the trip still waits behind the
  /// driver's current one, and when a started chained trip turns free.
  bool chainQueued = false;
  DateTime? chainFreeCancelAt;

  /// The cancel is free now because of the chain (no fee line).
  bool chainCancelFree(DateTime now) =>
      chainCancelFreeAt(chainQueued, chainFreeCancelAt, now);

  static bool chainCancelFreeAt(bool queued, DateTime? freeAt, DateTime now) =>
      queued || (freeAt != null && !now.isBefore(freeAt));
  DateTime? waitingNoShowAt;

  /// v0.18.51 §73: from when the waiting clock runs (device clock):
  /// `waiting.waitFrom`, else for a booked ride the later of Arrived and
  /// the pickup time; null for a live ride without it (Arrived applies).
  DateTime? waitingWaitFrom;

  /// v0.18.51 §73: the trip is a booked ride (its projection is kind
  /// scheduled with a pickup time); its terms read as a booked ride's.
  bool booked = false;

  /// A booked ride's pickup time (`scheduledAt`, device clock); null for a
  /// live ride.
  DateTime? bookedPickupAt;

  /// Q13: the last accepted back-to-searching came from an admin reassign,
  /// so the rider is not told their driver cancelled.
  bool reassignedByAdmin = false;

  /// The trip on screen lost its driver on a plain `searching` (the feed did
  /// not see the match, so it could not call it a driver cancel). Waiting
  /// goes back to the search. Only a whole server projection counts: the
  /// demo feed says `searching` each time it is opened.
  bool backToSearch = false;

  /// The last event was told as a driver cancel, so the rider may read that
  /// their driver cancelled.
  bool droppedByDriver = false;

  /// L-CANCELLED-BY-WHO: nothing says who made the last driver change.
  bool driverChangeUnsure = false;

  /// v0.18.7 (Q4): the server's road-route ETA as the last event carried
  /// it (every 30 s on the stream, on every projection). Null until the
  /// server has computed one, and while the driver waits at the pickup.
  TripEta? serverEta;

  /// Whether [eta] was built with the rider on board (its seconds are a
  /// drop-off time); pickup seconds are never carried into the trip.
  bool _etaOnBoard = false;

  /// v0.18.7: the rules this trip is charged by (`TripProjection.terms`):
  /// waiting, no-show, cancel and the pickup move limit, in the trip's
  /// currency. Null until a projection carried them.
  TripTerms? terms;

  /// v0.18.92 (BQ-M22): the server's `cancelPreview` from the newest
  /// projection (its freeUntil on the device clock). A projection without
  /// one clears it (searching, ended, no rule); null from an older server.
  CancelPreview? cancelPreview;

  /// v0.18.9 (G7 decision 1): the server's ride check of this trip.
  TripRideCheck? rideCheck;

  /// v0.18.9 (G7 decision 3): the newest route change and its answer.
  TripRouteChange? routeChange;

  /// v0.18.236 (plan job 21): the question about a longer ride.
  TripLongRide? longRide;

  /// v0.18.13 `headingCheck.freeCancel` (deep re-check M5): the server
  /// waives the cancel fee now; the preview must say free.
  bool headingFreeCancel = false;

  /// A route change that was answered since the screen last looked: once
  /// per change and status, so the rider is told once.
  TripRouteChange? takeRouteChangeOutcome() {
    final change = routeChange;
    if (change == null || change.pending) return null;
    if (!_routeOutcomesSeen.add('${change.changeId}:${change.status}')) {
      return null;
    }
    return change;
  }

  final Set<String> _routeOutcomesSeen = {};

  /// Marks the outcomes already there when the screen opens as told.
  void markRouteChangeSeen(TripRouteChange change) =>
      _routeOutcomesSeen.add('${change.changeId}:${change.status}');

  /// v0.18.7 (Q5): the waiting cost so far while the driver waits
  /// (`waiting.chargedSoFar`); null when not waiting or not said.
  Money? waitingChargedSoFar;
  int? waitingChargedSecondsNow;

  /// v0.18.7 (Q2/Q6): the cancel fee and its kind once the trip was
  /// cancelled (the rider's own cancel, or a no-show), from the projection.
  RiderCancelOutcomeFee? cancellation;

  /// v0.18.8 (`arrivedWaiting.pin`): the trip needs the rider PIN before
  /// Start, the PIN itself (rider view only) and whether the driver has
  /// entered it. The PIN shows while [showPin] is true.
  bool pinRequired = false;
  String? pickupPin;
  bool pinVerified = false;

  /// The PIN card shows from accept until the driver entered the code.
  bool get showPin =>
      pinRequired &&
      !pinVerified &&
      pickupPin != null &&
      (status == RideStatus.driverAssigned ||
          status == RideStatus.driverArriving ||
          status == RideStatus.driverWaiting);

  /// v0.18.8 (`arrivedWaiting.alerts`, owner decision 6): each waiting
  /// alert kind shows once per arrival; the screen takes new ones here.
  List<String> takeNewAlerts() {
    final fresh = List<String>.of(_newAlerts);
    _newAlerts.clear();
    return fresh;
  }

  /// The alerts the wait carries now, with the moment of each.
  Map<String, DateTime?> _alertsNow = const {};

  /// Whether the server still says [kind] of this wait (the driver may be
  /// away for a moment, see [waitingAlertTrueFrom]).
  bool hasWaitingAlert(String kind) =>
      status == RideStatus.driverWaiting && _alertsNow.containsKey(kind);

  /// From when the alert [kind] is true: a moment in the past = now. Null
  /// while it is not (the ride went on, or the clock stands still because
  /// the driver is away). A pause moves the end of the free wait, so an
  /// alert sent just before one is true again only at the moved moment.
  DateTime? waitingAlertTrueFrom(String kind) {
    if (!hasWaitingAlert(kind) || waitingAwaySince != null) return null;
    final sent = _alertsNow[kind];
    final moment = kind == alertNoShowPossible
        ? waitingNoShowAt
        : waitingFreeUntil;
    if (moment == null || sent == null || !moment.isAfter(sent)) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return moment;
  }

  final Set<String> _alertsSeen = {};
  final List<String> _newAlerts = [];

  /// Kept on the device as `trip|arrivedAt|kind` so a message already shown
  /// does not come back when the app is reopened during the same wait.
  static const alertsSeenKey = 'movera_waiting_alerts_seen_v1';
  static const _alertsKept = 40;
  Set<String>? _persistedAlerts;
  final List<String> _alertsBeforeLoad = [];
  bool _alertsLoadStarted = false;

  void _loadPersistedAlerts() {
    if (_alertsLoadStarted) return;
    _alertsLoadStarted = true;
    unawaited(() async {
      Set<String> kept = {};
      try {
        final prefs = await PreferencesStore.load();
        kept = {...?prefs.getStringList(alertsSeenKey)};
      } catch (_) {
        kept = {};
      }
      _persistedAlerts = kept;
      final waiting = List<String>.of(_alertsBeforeLoad);
      _alertsBeforeLoad.clear();
      var fresh = false;
      for (final entry in waiting) {
        fresh = _offerAlert(entry) || fresh;
      }
      if (fresh) onChange?.call();
    }());
  }

  bool _offerAlert(String entry) {
    final kept = _persistedAlerts;
    if (kept == null) {
      if (!_alertsBeforeLoad.contains(entry)) _alertsBeforeLoad.add(entry);
      return false;
    }
    if (!_alertsSeen.add(entry) || kept.contains(entry)) return false;
    kept.add(entry);
    _newAlerts.add(entry.substring(entry.lastIndexOf('|') + 1));
    final list = kept.toList();
    final trimmed = list.length > _alertsKept
        ? list.sublist(list.length - _alertsKept)
        : list;
    unawaited(() async {
      try {
        await (await PreferencesStore.load()).setStringList(
          alertsSeenKey,
          trimmed,
        );
      } catch (_) {
        // Only a convenience: at worst the message shows once more.
      }
    }());
    return true;
  }

  void _takeAlerts(RideRealtimeEvent event) {
    if (event.status != RideStatus.driverWaiting) return;
    final arrival = event.waitingArrivedAt?.toUtc().toIso8601String() ?? '';
    for (final kind in event.waitingAlerts) {
      _offerAlert('${event.tripId}|$arrival|$kind');
    }
  }

  /// A new PIN (the trip changed driver) replaces the old one and is shown
  /// again until that driver enters it; `pinVerified` follows every
  /// projection (a `trip_projection` event after the driver's check).
  void _takePin(RideRealtimeEvent event) {
    pinRequired = event.pinRequired ?? pinRequired;
    final pin = event.pickupPin;
    if (pin != null && pin != pickupPin) {
      pickupPin = pin;
      pinVerified = false;
    }
    pinVerified = event.pinVerified ?? pinVerified;
    if (event.status.isTerminal) clearPin();
  }

  /// The trip is over (404 `pin_trip_over`, or an end status): no PIN.
  void clearPin() {
    pickupPin = null;
    pinRequired = false;
  }

  /// `GET /trips/{id}/pin` answered (same value as `pickupPin`).
  void setFetchedPin(String pin) {
    if (RegExp(r'^\d{4}$').hasMatch(pin)) pickupPin = pin;
  }

  /// v0.18.7 (item 4): a pickup the server moved (a `pickup_moved` event,
  /// or a projection whose pickup differs from the one this screen shows).
  /// Waiting takes it once to re-draw the route and say so.
  ({String address, double lat, double lng})? takeMovedPickup() {
    final moved = _movedPickup;
    _movedPickup = null;
    return moved;
  }

  ({String address, double lat, double lng})? _movedPickup;

  void _takePickup(RideRealtimeEvent event) {
    final pickup = event.pickup;
    if (pickup == null) return;
    final moved =
        GeoDistance.metersBetween(
          pickupLat,
          pickupLng,
          pickup.lat,
          pickup.lng,
        ) >
        1;
    if (!moved && event.kind != RealtimeKind.pickupMoved) return;
    pickupLat = pickup.lat;
    pickupLng = pickup.lng;
    _movedPickup = pickup;
    // M32 (L-MOVED-ETA-JUMP): the server empties the trip's time on a move
    // until the road answer for the NEW pickup is there. The kept time was
    // to the OLD pickup: drop it and the carried seconds, so the card says
    // "on the way" until the new time comes (a time sent with the move is
    // the new one and stays).
    if (event.eta == null && event.etaSeconds == null) {
      serverEta = null;
      _pickupMovedNoTime = true;
    }
  }

  /// M32: a pickup move came without a time; the seconds the screen
  /// carried were to the old pickup and are not carried on.
  bool _pickupMovedNoTime = false;

  /// v0.18.7: the server facts an event carries whatever the ordering
  /// verdict on its status: the ETA (no version change on the tick), the
  /// terms, the waiting cost, the cancellation and the pickup.
  /// How the ride is paid, on every projection that is not older than what
  /// this phone knows (an old answer never brings the old method back).
  void Function(Map<Object?, Object?> payment)? onPayment;

  void _takePayment(RideRealtimeEvent event, RideSession session) {
    final payment = event.ridePayment;
    if (payment == null) return;
    final known = session.projectionVersionOf(event.tripId);
    final version = event.version;
    if (known != null && version != null && version < known) return;
    onPayment?.call(payment);
  }

  /// The price, the car class and what belongs to them, of every trip that
  /// is not older than what this phone knows: a repeat of the version after
  /// a reopen counts too. Called before the session hears of the event.
  void _takePrice(RideRealtimeEvent event) {
    final session = _ride ?? AppScope.instance.ride;
    final version = event.version ?? event.sequence;
    final known = _priceVersion;
    if ((known != null && version < known) ||
        session.isOlderTrip(event.tripId, event.version) ||
        (persistRideSnapshot && session.isOlderTrip(event.tripId, version))) {
      return;
    }
    _priceVersion = version;
    // Lane B job 1 (owner D6): every whole projection says the credit and
    // the pay-in-car amount again; absent = none.
    if (event.payload[wholeProjectionKey] == true) {
      moveraCredit = event.moveraCredit;
      payInCar = event.tripCashToCollect;
    }
    final price = TripPrice.ofEvent(event);
    if (price == null) return;
    fare = price.fare;
    cardOffMinor = price.cardOffMinor;
    categoryId = price.categoryId ?? categoryId;
    walletMinor = price.walletMinor ?? walletMinor;
    if (!price.shownAt(event.status)) return;
    if (TripPrice.beforeBoarding(event.status)) {
      fareBeforeBoarding = price.fare;
      discountBeforeBoarding = price.discountMinor ?? discountBeforeBoarding;
    }
    if (!persistRideSnapshot) return;
    session.observeTripPrice(price);
    _unsavedPrice = price;
  }

  /// The price of a route change the server made: shown until a trip says
  /// it again.
  void routeChanged(Money fare, int discountMinor) {
    fareBeforeBoarding = fare;
    discountBeforeBoarding = discountMinor;
  }

  void _takeServerFacts(RideRealtimeEvent event) {
    terms = event.terms ?? terms;
    // A whole projection says whether a preview applies.
    if (event.payload[wholeProjectionKey] == true) {
      cancelPreview = event.cancelPreview?.onDevice(ServerClock.toDevice);
      // Fix job 5 (owner Q3 + Q5): a trip taken next by a driver on a trip.
      // L-NOSHOW-65: read before the driver arrives too, not only after.
      chainQueued = event.chainQueued;
      chainFreeCancelAt = _onDevice(event.chainFreeCancelAt);
      // v0.18.108 (job C9b): a whole projection says whether the open stop
      // is away; only on board.
      stopAway = event.stopAway && _onBoard.contains(event.status);
    }
    rideCheck = event.rideCheck ?? rideCheck;
    routeChange = event.routeChange ?? routeChange;
    longRide = event.longRide ?? longRide;
    headingFreeCancel = event.headingFreeCancel ?? headingFreeCancel;
    final eta = event.eta;
    if (eta != null) {
      final known = serverEta;
      if (known == null || !eta.at.isBefore(known.at)) serverEta = eta;
      _pickupMovedNoTime = false;
    }
    final cancellation = event.cancellation;
    if (cancellation != null) this.cancellation = cancellation;
    _takePickup(event);
    _takePin(event);
    _takeAlerts(event);
  }

  /// rider-u23: the driver who dropped the trip when the feed went straight
  /// to another driver (the polls never saw the `searching` between).
  /// Waiting takes it once to say so and to forget the old arrival.
  MatchedDriver? takeReplacedDriver() {
    final replaced = _replacedDriver;
    _replacedDriver = null;
    return replaced;
  }

  MatchedDriver? _replacedDriver;
  RideStatus? _lastPersistedStatus;
  int? _lastVersion;
  DateTime? _lastServerTime;
  void Function()? onChange;

  /// R-O1: how far the driver has driven with the rider on board, in
  /// metres: the route progress summed from the driver's fixes since the
  /// first one after boarding. Contract v0.3.0 has no driven distance on
  /// the projection, so this is what the ended-early receipt shows. In
  /// memory: a reload mid-trip counts from the next fix again.
  int get drivenMeters => _drivenMeters.round();
  double _drivenMeters = 0;
  double? _drivenFromLat;
  double? _drivenFromLng;

  static const _onBoard = {
    RideStatus.tripStarted,
    RideStatus.tripInProgress,
    RideStatus.approachingDropoff,
  };

  void _trackDriven(double lat, double lng) {
    if (!_onBoard.contains(status)) return;
    final fromLat = _drivenFromLat;
    final fromLng = _drivenFromLng;
    if (fromLat != null && fromLng != null) {
      _drivenMeters += GeoDistance.metersBetween(fromLat, fromLng, lat, lng);
    }
    _drivenFromLat = lat;
    _drivenFromLng = lng;
  }

  /// Re-evaluates staleness on a timer, independent of new fixes arriving.
  /// Without this, a marker whose updates simply stopped (a dropped
  /// connection, a crashed driver client) never registers as stale, because
  /// [DriverEta.fromFix] — the only other place staleness is computed — only
  /// runs when an event actually arrives.
  static const _staleCheckInterval = Duration(seconds: 5);

  /// rider-r4-13: `acceptedAt` and `waiting.arrivedAt` are server stamps;
  /// the waiting-fee clock and the cancel-fee preview measure from them
  /// with the device clock, so they are moved onto it (a phone 90 s fast
  /// would otherwise show the fee 90 s early).
  static DateTime? _onDevice(DateTime? server) =>
      server == null ? null : ServerClock.toDevice(server);

  void _takeWaitingDeadlines(RideRealtimeEvent event) {
    waitingFreeUntil = _onDevice(event.waitingFreeUntil);
    waitingNoShowAt = _onDevice(event.waitingNoShowAt);
    // v0.18.93 (contract.json#autoArrive): null again when the clock goes on.
    waitingAwaySince = _onDevice(event.waitingAwaySince);
    _alertsNow = event.waitingAlertTimes.map(
      (kind, at) => MapEntry(kind, _onDevice(at)),
    );
    waitingWaitFrom = waitFromOf(
      waitFrom: _onDevice(event.waitingWaitFrom),
      arrivedAt: _onDevice(event.waitingArrivedAt),
      bookedPickupAt: _onDevice(event.bookedPickupAt),
    );
  }

  /// contract.json#bookedRide0_18_51.waitFrom.field: the server's waitFrom;
  /// from an older server the later of Arrived and a booked ride's pickup
  /// time; null for a live ride (its clock is Arrived).
  static DateTime? waitFromOf({
    DateTime? waitFrom,
    DateTime? arrivedAt,
    DateTime? bookedPickupAt,
  }) {
    if (waitFrom != null) return waitFrom;
    if (bookedPickupAt == null) return null;
    if (arrivedAt == null || arrivedAt.isBefore(bookedPickupAt)) {
      return bookedPickupAt;
    }
    return arrivedAt;
  }

  void _clearWaitingDeadlines() {
    waitingFreeUntil = null;
    waitingAwaySince = null;
    waitingNoShowAt = null;
    waitingWaitFrom = null;
    _alertsNow = const {};
    // A new arrival (another driver) may send its alerts again.
    _alertsSeen.clear();
    _newAlerts.clear();
  }

  void start({
    required String rideId,
    MatchedDriver? initial,
    RideStatus? initialStatus,
    void Function()? onChange,
  }) {
    driver = initial;
    // RIDE-7: a restored ride resumes from its own stage (for example in
    // trip), not from the "driver assigned" default.
    if (initialStatus != null &&
        (initialStatus.isMatched || initialStatus.isCompletedSurface)) {
      status = initialStatus;
    }
    // rider-u45: a restored wait has a clock from the start; the server's
    // own stamp replaces it when a projection carries one. Without this
    // the screen fell back to "now" on every rebuild.
    if (status == RideStatus.driverWaiting) waitingSince ??= DateTime.now();
    this.onChange = onChange;
    _loadPersistedAlerts();
    // rider-26: a restored matched ride tells the server feed what the
    // rider last saw, so a first poll that says `searching` is read as the
    // driver drop it is (and Waiting goes back to the search).
    final realtime = _realtime;
    if (realtime is ApiRideRealtime && status.isMatched) {
      realtime.primeShown(rideId: rideId, status: status, driverId: driver?.id);
    }
    // A fresh subscription is a fresh feed; only its own errors degrade it.
    connectionDegraded = false;
    _sub?.cancel();
    _staleCheck?.cancel();
    _countdown?.cancel();
    _sub = _realtime
        .subscribe(rideId)
        .listen(
          (event) {
            // A location fix is independently useful even when the status it
            // arrived with is rejected as stale by backendReconcile: dropping the
            // whole event discarded a possibly-newer coordinate along with a
            // status the app had already superseded. Only skip the status/signal
            // side when the event is rejected; the position always applies if it
            // is not itself older than what is already tracked.
            final eventVersion = event.version ?? event.sequence;
            _takePrice(event);
            final accepted =
                !persistRideSnapshot ||
                (_ride ?? AppScope.instance.ride).backendReconcile(
                  event.status,
                  id: event.tripId,
                  version: eventVersion,
                  updatedAt: event.serverTime ?? event.occurredAt,
                ) ||
                _dropAlreadyInSession(event);
            final statusChanged = accepted && event.status != status;
            _takeServerFacts(event);
            _takePayment(event, _ride ?? AppScope.instance.ride);
            if (accepted) {
              backToSearch =
                  persistRideSnapshot &&
                  event.payload[wholeProjectionKey] == true &&
                  status.isMatched &&
                  _backInSearch(event.status) &&
                  !_heldBooking(event);
              droppedByDriver = event.toldAsDriverCancel;
              status = event.status;
              lastSignal = event.signal;
              signalMessage = event.message;
              reassignedByAdmin = event.isAdminReassign;
              driverChangeUnsure = event.isDriverChangeUnsure;
              _lastVersion = eventVersion;
              _lastServerTime = event.serverTime ?? _lastServerTime;
              if (event.status.isSearching ||
                  event.status == RideStatus.cancelledByDriver) {
                // Back in dispatch: the next accept starts new clocks.
                acceptedAt = null;
                waitingSince = null;
                _clearWaitingDeadlines();
              } else if (event.kind == RealtimeKind.driverCancelled &&
                  event.status.isMatched) {
                // rider-u23: another driver already took the dropped trip; the
                // new accept starts new clocks too.
                _replacedDriver = driver;
                acceptedAt = null;
                waitingSince = null;
                _clearWaitingDeadlines();
              }
              if (event.cashToCollect case final cash?) {
                cashToCollect = cash;
                finishedEarly = event.finishedEarly;
              }
              // Q5: the waiting cost grows while the driver waits; it is
              // over (and in the fare) once the rider is on board.
              if (event.status == RideStatus.driverWaiting) {
                waitingChargedSoFar =
                    event.waitingChargedSoFar ?? waitingChargedSoFar;
                waitingChargedSecondsNow =
                    event.waitingChargedSecondsNow ?? waitingChargedSecondsNow;
              } else {
                waitingChargedSoFar = null;
                waitingChargedSecondsNow = null;
              }
              // The car is there: no ETA while arrived (Q4).
              if (event.status == RideStatus.driverWaiting) serverEta = null;
              acceptedAt = _onDevice(event.acceptedAt) ?? acceptedAt;
              if (event.bookedPickupAt != null) {
                booked = true;
                bookedPickupAt = _onDevice(event.bookedPickupAt);
              }
              if (event.waitingArrivedAt != null) {
                waitingSince = _onDevice(event.waitingArrivedAt);
                _takeWaitingDeadlines(event);
              } else if (event.status == RideStatus.driverWaiting) {
                waitingSince ??= DateTime.now();
              }
            } else if (_carriesCurrentClocks(event, eventVersion)) {
              // rider-u45: the projection's `acceptedAt` and `waiting.arrivedAt`
              // are server facts about this trip whatever the ordering verdict
              // on its status. After a reload the first projection repeats the
              // version the restore seeded and is rejected as a duplicate;
              // dropping its stamps restarted the waiting clock and the
              // free-cancel preview on the device clock.
              acceptedAt = _onDevice(event.acceptedAt) ?? acceptedAt;
              if (event.bookedPickupAt != null) {
                booked = true;
                bookedPickupAt = _onDevice(event.bookedPickupAt);
              }
              if (event.waitingArrivedAt != null) {
                waitingSince = _onDevice(event.waitingArrivedAt);
                _takeWaitingDeadlines(event);
              }
            }
            final next = event.driver;
            if (next != null) {
              // Another driver: the first one's place and time are not his.
              final shown = driver;
              if (shown != null && shown.id != next.id) {
                eta = null;
                serverEta = status == RideStatus.driverWaiting
                    ? null
                    : event.eta;
              }
              driver = next;
            }
            final incomingLocationAt = event.locationAt ?? event.at;
            final currentLocationAt = eta?.locationAt;
            final isNewerFix =
                currentLocationAt == null ||
                !incomingLocationAt.isBefore(currentLocationAt);
            // v0.18.7: the server ETA (road route, every 30 s) is what
            // both apps show; its tick keeps the marker fresh while a
            // parked driver's phone sends few fixes.
            // Live 5+5 test 2026-11-08 (arrival time = start time for
            // 8-10 s): on board, a PICKUP ETA (the server's stored one
            // still rides on the rider_onboard projection until the next
            // 30 s tick) never gives the arrival time, nor do the pickup
            // seconds from before boarding; the sheet shows the "trip in
            // progress" texts until a drop-off ETA arrives.
            final onBoard = DriverEta.isInTrip(status);
            final known = serverEta;
            final routed =
                status == RideStatus.driverWaiting ||
                    (onBoard && known != null && known.toPickup)
                ? null
                : known;
            final eventSeconds = onBoard && event.eta?.toPickup == true
                ? null
                : event.etaSeconds;
            final carriedSeconds =
                (onBoard && !_etaOnBoard) || _pickupMovedNoTime
                ? null
                : eta?.seconds;
            final routedAt = routed == null
                ? null
                : _onDevice(routed.at) ?? routed.at;
            if (event.latitude != null &&
                event.longitude != null &&
                isNewerFix) {
              _trackDriven(event.latitude!, event.longitude!);
              eta = DriverEta.fromFix(
                latitude: event.latitude!,
                longitude: event.longitude!,
                pickupLat: pickupLat,
                pickupLng: pickupLng,
                destinationLat: destinationLat,
                destinationLng: destinationLng,
                locationAt: incomingLocationAt,
                etaSeconds: eventSeconds,
                status: status,
                server: routed,
                serverEtaAt: routedAt,
                estimate: !onBoard,
              );
              _etaOnBoard = onBoard;
            } else if (eta != null && eta!.locationAt != null) {
              eta = DriverEta.fromFix(
                latitude: eta!.latitude ?? pickupLat,
                longitude: eta!.longitude ?? pickupLng,
                pickupLat: pickupLat,
                pickupLng: pickupLng,
                destinationLat: destinationLat,
                destinationLng: destinationLng,
                locationAt: eta!.locationAt!,
                etaSeconds: eventSeconds ?? carriedSeconds,
                status: status,
                server: routed,
                serverEtaAt: routedAt,
                estimate: !onBoard,
              );
              _etaOnBoard = onBoard;
            }
            // Also persist an accepted event that confirms the current stage
            // when that stage is not stored yet (start never stores a stage it
            // could not prove, RIDE-7).
            if (statusChanged ||
                _unsavedPrice != null ||
                (accepted && _lastPersistedStatus != status)) {
              unawaited(_persistLiveStatus());
            }
            this.onChange?.call();
          },
          onError: (Object error) {
            connectionDegraded = true;
            this.onChange?.call();
          },
          onDone: () {
            connectionDegraded = true;
            this.onChange?.call();
          },
        );
    unawaited(_persistLiveStatus());
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = eta;
      final s = current?.seconds;
      if (current == null || s == null || current.stale || s <= 0) return;
      final next = current.countedDown(1);
      eta = next;
      // Rebuild only when the shown minute changes.
      if ((s / 60).ceil() != (next.seconds! / 60).ceil()) this.onChange?.call();
    });
    _staleCheck = Timer.periodic(_staleCheckInterval, (_) {
      final current = eta;
      if (current == null) return;
      final refreshed = current.withStalenessCheckedAt(DateTime.now());
      if (identical(refreshed, current)) return;
      eta = refreshed;
      this.onChange?.call();
    });
  }

  /// Whether [event], refused as a repeat, is the driver drop the shared
  /// session already took (the search screen heard it while it was closing)
  /// and this screen still shows the driver. Only the session's own version
  /// counts, so an old replayed event never takes a real driver away.
  bool _dropAlreadyInSession(RideRealtimeEvent event) {
    bool dropped(RideStatus s) =>
        _backInSearch(s) || s == RideStatus.cancelledByDriver;
    final session = _ride ?? AppScope.instance.ride;
    return status.isMatched &&
        dropped(event.status) &&
        dropped(session.status) &&
        event.tripId.trim() == session.rideId?.trim() &&
        event.version != null &&
        event.version == session.authoritativeVersion &&
        !_heldBooking(event);
  }

  /// The wire's `searching` (a `requested` trip has no search yet).
  static bool _backInSearch(RideStatus s) =>
      s.isSearching && s != RideStatus.bookingRequested;

  /// A booked ride whose driver was not yet on the way.
  bool _heldBooking(RideRealtimeEvent event) =>
      (booked || event.bookedPickupAt != null) &&
      status == RideStatus.driverAssigned;

  /// Whether a rejected [event] is still current enough for its clock
  /// stamps to apply: not older than the last accepted version, and not a
  /// return to dispatch (which starts new clocks when it is accepted).
  bool _carriesCurrentClocks(RideRealtimeEvent event, int eventVersion) {
    if (event.status.isSearching ||
        event.status == RideStatus.cancelledByDriver) {
      return false;
    }
    final last = _lastVersion;
    return last == null || eventVersion >= last;
  }

  /// Set when the realtime stream itself errors or closes (see M-05). Waiting
  /// renders it as a "live updates paused" banner with a Retry (D-015), so a
  /// dead feed no longer looks like a stationary driver.
  bool connectionDegraded = false;

  /// Saves what changed: the stage, and the price a trip brought.
  Future<void> _persistLiveStatus() async {
    if (!persistRideSnapshot || status.isTerminal) return;
    if (_lastPersistedStatus == status && _unsavedPrice == null) return;
    await RideSnapshotStore.edit((stored) {
      if (status.isTerminal) return null;
      final price = _unsavedPrice;
      _unsavedPrice = null;
      final priced = price != null && stored.rideId?.trim() == price.tripId
          ? price.onto(stored)
          : stored;
      // RIDE-7: never move the stored ride backwards. A later stage stored
      // with the same or a newer server version stays; only a newer version
      // (for example a fresh match after a driver drop) may replace it.
      if (_lastPersistedStatus == status || _wouldRegress(stored)) {
        return TripPrice.same(priced, stored) ? null : priced;
      }
      _lastPersistedStatus = status;
      return priced.copyWith(
        status: status,
        savedAt: DateTime.now(),
        driver: driver ?? stored.driver,
        version: _lastVersion,
        serverUpdatedAt: _lastServerTime?.toUtc(),
      );
    });
  }

  bool _wouldRegress(RideSnapshot stored) {
    if (stored.status.isTerminal || stored.status.index <= status.index) {
      return false;
    }
    final incoming = _lastVersion;
    final current = stored.version;
    if (incoming == null) return true;
    return current != null && incoming <= current;
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
    _staleCheck?.cancel();
    _countdown?.cancel();
    _staleCheck = null;
  }
}
