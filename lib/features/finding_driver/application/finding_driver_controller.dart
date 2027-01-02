import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/search_step.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/app/router/ride_navigator.dart';
import 'package:movera_rider/core/analytics/analytics.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/api/mutation_attempt.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/core/contracts/cancel_reasons.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/promotions/data/trip_discount_refresh.dart';
import 'package:movera_rider/core/contracts/raise_limit.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/core/contracts/trip_status.dart';
import 'package:movera_rider/core/contracts/trip_terms.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';
import 'package:movera_rider/core/debug/web_qa_hooks.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/maps/quoted_route.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/finding_driver/application/cancel_send_guard.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/finding_driver/domain/nearby_vehicle.dart';
import 'package:movera_rider/features/finding_driver/domain/search_copy.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/trip_price.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

part 'finding_driver_controller_cancel.dart';
part 'finding_driver_controller_edits.dart';
part 'finding_driver_controller_outbox.dart';
part 'finding_driver_controller_outcome.dart';
part 'finding_driver_controller_raise.dart';
part 'finding_driver_controller_search.dart';
part 'finding_driver_controller_upgrade.dart';

/// What happened when the rider cancelled the search (cancel-first).
enum SearchCancelResult {
  /// The server confirmed the cancel (or no longer knows the ride). Local
  /// state is committed: cancelled, archived to History, snapshot cleared.
  confirmed,

  /// The server could not be reached. The cancel sits in the pending-cancel
  /// outbox with its idempotency key and is retried on reconnect or launch.
  /// Nothing is committed (RC-03): the search shows "Cancelling…" and keeps
  /// listening, so a driver who accepted meanwhile is not lost. The server's
  /// answer commits it, or brings the match.
  queued,

  /// The server refused with 409: a driver accepted the ride first. Nothing
  /// was committed; the search keeps listening and resyncs so the rider is
  /// moved to the matched screen.
  driverAccepted,

  /// The server refused (410/422): the ride can no longer be cancelled.
  /// Nothing was committed; realtime reports the real outcome.
  rejected,

  /// The server refused with `409 version_mismatch` (X7): the trip changed
  /// since this screen read it. Nothing was committed or re-sent; the
  /// search resyncs and the rider decides again.
  stale,

  /// rider-u98: the server could not be reached and the cancel could not
  /// be written to the outbox either (storage refused it), so nothing
  /// would retry it. Nothing was committed; the search goes on and the
  /// rider can try again.
  unsent,

  /// The cancel costs more now than the rider was shown: not sent and not
  /// kept; the screen asks again with the fee of now.
  feeRose,

  /// Nothing to do: already cancelled, finished, matched or disposed.
  ignored,
}

class FindingDriverController {
  FindingDriverController({
    FindingDriverRepository? store,
    RideRealtime? realtime,
    RideSession? ride,
    ApiClient? api,
    OnDemandArchiveWriter? historyArchiveWriter,
    this.delayedAfter = SearchCopy.delayedAfter,
    Duration? priceBumpAfter,
    this.searchTimeout = const Duration(minutes: 3),
    this.serverCheckEvery = const Duration(seconds: 15),
    DateTime Function()? now,
    CardActionConfirmer? confirmer,
  }) : _now = now ?? DateTime.now,
       _confirmer = confirmer,
       priceBumpAfter =
           priceBumpAfter ??
           (AppScope.instance.environment.allowsMockTransport
               ? SearchCopy.demoPriceBumpAfter
               : SearchCopy.priceBumpAfter),
       _store = store ?? FindingDriverRepository(),
       _realtime = realtime ?? AppScope.instance.rideRealtime,
       _ride = ride,
       _api = api,
       _historyArchiveWriter = historyArchiveWriter;

  static FindingDriverController? active;

  /// The bank's check of a raise (the app's own when null).
  final CardActionConfirmer? _confirmer;

  final FindingDriverRepository _store;
  final RideRealtime _realtime;
  final RideSession? _ride;
  final ApiClient? _api;
  final OnDemandArchiveWriter? _historyArchiveWriter;

  /// The wall clock the search's elapsed time is read from.
  final DateTime Function() _now;
  final Duration delayedAfter;

  /// When the "raise your offer" card appears, if no driver has accepted.
  final Duration priceBumpAfter;

  /// ARCH-3: after this long without a driver the rider is offered "Still
  /// looking for a driver" (keep searching or cancel) and the server is asked
  /// for the ride's state. It is a UI mark only: the ride ends as "no driver
  /// found" when the server says so, never on this client timer.
  final Duration searchTimeout;

  /// While still looking, how often the server is asked again.
  final Duration serverCheckEvery;
  final MutationAttempt _pickupMutation = MutationAttempt('ride-pickup');
  final MutationAttempt _priceMutation = MutationAttempt('ride-price');
  final MutationAttempt _reasonMutation = MutationAttempt('ride-cancel-reason');
  Timer? _tick;
  StreamSubscription<RideRealtimeEvent>? _sub;
  bool _assigned = false;
  bool _cancelled = false;
  bool _cancelInFlight = false;

  /// RC-03: the rider's cancel is in the outbox, not yet confirmed.
  bool _cancelQueued = false;
  String? _queuedReasonId;
  StreamSubscription<PendingCancelOutcome>? _outboxSub;
  void Function()? _onCancelRefused;

  /// R-O2: the last queued-cancel refusal was the outbox dropping it
  /// because the trip changed first, not a server refusal.
  bool get lastRefusalWasStale => _lastRefusalStale;
  bool _lastRefusalStale = false;

  /// The queued cancel was not sent: it costs more than the rider was shown,
  /// so the screen asks again.
  bool get lastRefusalAsksAgain => _lastRefusalAsksAgain;
  bool _lastRefusalAsksAgain = false;
  bool _terminated = false;
  bool _disposed = false;

  /// Bad net: one upgrade offer is one request. After a lost answer the
  /// next tap sends the same key and the same body again (the server uses
  /// an offer once: a new key would get 409 upgrade_quote_used for an
  /// upgrade that was done). Kept only while the answer is lost (no
  /// network, timeout, 5xx); a real answer drops it. Keyed by upgradeQuoteId.
  final Map<String, (String, Map<String, dynamic>)> _upgradeSends = {};
  bool _delayedLogged = false;
  bool _bumpDismissed = false;

  /// The rider opened the raise card themself ([openPriceBump]).
  bool _bumpOpened = false;
  bool _priceUpdated = false;
  bool _editInFlight = false;
  bool _assignmentPending = false;
  bool _stillLooking = false;
  bool _stillLookingDismissed = false;
  bool _serverCheckInFlight = false;

  /// Contract v0.3.0 realtime gate: the server's sequence and eventId,
  /// `sequence <= last` dropped, nothing but payment/rating/message after a
  /// terminal status.
  final RealtimeGate _gate = RealtimeGate();
  int _nearbyRequestEpoch = 0;
  int _pickupUpdateEpoch = 0;
  int _editEpoch = 0;

  /// rider-u96: the edit that was in flight when the rider tapped Cancel.
  /// The cancel moves [_editEpoch] on, but until it commits, an answer the
  /// server already applied for that edit still counts.
  int? _editRacedByCancel;
  RideSnapshot? _snapshot;
  double? _catalogPrice;
  void Function()? _onMatched;
  void Function(RideStatus status)? _onTerminal;
  void Function(RideStatus status)? _onCompleted;
  void Function(int elapsed)? _onTick;
  int timeoutLogs = 0;
  int elapsedSeconds = 0;
  String? offerConfirmation;
  String? editFeedback;

  /// The last raise got no answer: the fare it would make, in minor units.
  /// A trip with that fare says it was made after all.
  int? _lostRaiseMinor;

  /// Called when such a raise turns out to be made: "Couldn't update offer"
  /// is no longer true; [editFeedback] says what is, when there is a word.
  void Function()? onLostRaiseMade;
  MatchedDriver? matchedDriver;
  List<NearbyVehicle> nearby = const [];

  RideSession get ride => _ride ?? AppScope.instance.ride;
  ApiClient get api => _api ?? AppScope.instance.api;

  /// The admin's search step to show (contract `TripProjection.searchStep`),
  /// or null; a keep_waiting step already answered is not shown again.
  TripSearchStep? searchStep;
  final Set<String> _answeredSteps = {};

  /// v0.18.152 (contract.json#bookedRideSeen.searchSeen): the pickup time
  /// (device clock) of a booked ride being searched like a normal ride;
  /// null for a live ride. The trip's projection says so (kind scheduled).
  DateTime? bookedPickupAt;

  /// True while this search is a booked ride's (v0.18.152).
  bool get booked => bookedPickupAt != null;

  /// v0.18.152: the server's `cancelPreview` of the booked ride being
  /// searched (a booked cancel under 1 h before the pickup costs the
  /// booking fee); null for a live search, which cancels free.
  CancelPreview? cancelPreview;

  /// The ride a kept or refused cancel was asked again for: it has a cancel
  /// fee, also while the projection has not said yet that it is booked.
  String? _feeAskedFor;

  /// Whether a cancel of this search goes by the server's fee ([booked], or
  /// the server said one when a cancel was not taken). False: free.
  bool get cancelHasFee =>
      booked || (_feeAskedFor != null && _feeAskedFor == _cancelRideId);

  String? get _cancelRideId => (ownedRideId ?? ride.rideId)?.trim();

  /// The cancel is asked again with [preview], the server's fee of now.
  void askCancelWith(CancelPreview preview) {
    cancelPreview = preview;
    _feeAskedFor = _cancelRideId;
  }

  /// What the server charged for the rider's cancel; null: it has not said.
  RiderCancelOutcomeFee? cancelOutcome;
  bool keepWaitingInFlight = false;

  /// `POST /trips/{tripId}/keep-waiting { answer: wait | stop }`: wait
  /// moves the search end by the step's minutes; stop is the normal free
  /// cancel, which the trip's own events then end. False when it failed
  /// (the step stays so the rider can try again).
  Future<bool> answerKeepWaiting({required bool wait}) async {
    final step = searchStep;
    final id = ride.rideId;
    if (step == null || id == null || keepWaitingInFlight) return false;
    keepWaitingInFlight = true;
    try {
      await api.post(
        api.tripPath(id, 'keep-waiting'),
        body: {'answer': wait ? 'wait' : 'stop'},
        idempotencyKey: 'keep-waiting-${step.id}-${wait ? 'wait' : 'stop'}',
      );
      _answeredSteps.add(step.id);
      if (identical(searchStep, step)) searchStep = null;
      return true;
    } catch (error) {
      AppLog.warning(
        'ride.keep_waiting_failed',
        extra: {'rideId': id, 'error': '$error'},
      );
      return false;
    } finally {
      keepWaitingInFlight = false;
    }
  }

  /// Stable identity captured when this Finding owner started. Unlike the
  /// process-wide RideSession, this cannot be overwritten by a concurrent
  /// booking response before ownership is reconciled.
  String? get ownedRideId => _snapshot?.rideId?.trim();

  RideSnapshot? get ownershipSnapshot => _snapshot;

  int get matchCount => _assigned ? 1 : 0;

  /// True while a cancel request is waiting for the server's answer.
  bool get cancelInFlight => _cancelInFlight;

  /// True once the rider's cancel has been committed locally.
  bool get cancelled => _cancelled;

  /// True while the rider's cancel waits in the outbox for the server
  /// (offline). The ride is still live until the server answers.
  bool get cancelQueued => _cancelQueued && !_cancelled && !_terminated;
  bool get editInFlight => _editInFlight;
  bool get isDelayed => elapsedSeconds >= delayedAfter.inSeconds;

  /// True once the search passed [searchTimeout] without a driver. The ride
  /// is still searching on the server.
  bool get stillLooking =>
      _stillLooking && !_assigned && !_cancelled && !_terminated;

  /// The "Still looking for a driver" card (Keep searching / Cancel request).
  bool get showStillLooking =>
      stillLooking &&
      !_stillLookingDismissed &&
      !_cancelInFlight &&
      !_cancelQueued &&
      !_assignmentPending;

  /// v0.18.39 §63 (P17): the server ended this booked ride, no driver found.
  bool get noDriverFound => searchStep?.kind == 'no_driver_found';

  bool get showPriceBump =>
      !noDriverFound &&
      (_bumpOpened ||
          (elapsedSeconds >= priceBumpAfter.inSeconds && !_bumpDismissed)) &&
      canRaise &&
      !_assigned &&
      !_assignmentPending &&
      !_cancelQueued &&
      !_cancelled &&
      !_terminated;
  double get currentPrice => _snapshot?.price ?? 0;

  /// PROMOTIONS price (0.18.213): what Movera takes off this trip's fare
  /// (the trip's own discount fare line); 0 without one.
  int get moveraDiscountMinor => _snapshot?.moveraDiscountMinor ?? 0;

  /// What the rider pays, shown while searching: [currentPrice] less
  /// [moveraDiscountMinor]. [currentPrice] itself without a discount.
  double get payPrice => _snapshot?.payPrice ?? 0;

  /// The rider opened the card from "Raise your offer": it shows even over
  /// the still-looking card.
  bool get priceBumpOpened => _bumpOpened && showPriceBump;

  /// Owner, live test 2026-10-26: "while search and wait long time can't
  /// add money". The card showed once, at 45 s, and never again after a
  /// raise or Keep waiting, and the still-looking card hid it after 3 min.
  /// While the search runs and the fare is below its ceiling ([canRaise],
  /// G4-E4) the rider can open it again at any time.
  bool get canOpenRaise =>
      !noDriverFound &&
      !_assigned &&
      !_assignmentPending &&
      !_cancelInFlight &&
      !_cancelQueued &&
      !_cancelled &&
      !_terminated &&
      _snapshot != null &&
      canRaise;

  /// "Raise your offer" shows while the card is closed.
  bool get showRaiseEntry => canOpenRaise && !showPriceBump;

  /// The raise card on the search sheet: not under the still-looking card,
  /// unless the rider opened it themself.
  bool get showPriceBumpCard =>
      showPriceBump && (!showStillLooking || priceBumpOpened);

  void openPriceBump() {
    if (!canOpenRaise) return;
    _bumpOpened = true;
    editFeedback = null;
    _onTick?.call(elapsedSeconds);
    _reportQa();
  }

  /// Q7: the currency of this trip (its pickup's zone). [currentPrice] and
  /// [maxOfferPrice] are whole units of it.
  String get currency => _snapshot?.currency ?? Money.defaultCurrency;

  /// Contract v0.18.6 `RiderAppConfig.raisePrice.maxFactor` of the trip's
  /// zone (owner G4-E4 "2×, admin can change"). The Finding screen sets it
  /// from the zone's config and again on every new config version.
  double get raiseMaxFactor => _raiseMaxFactor;
  double _raiseMaxFactor = RaiseLimit.defaultMaxFactor;
  set raiseMaxFactor(double value) {
    final valid = RaiseLimit.validFactor(value);
    if (valid == null || valid == _raiseMaxFactor) return;
    _raiseMaxFactor = valid;
    _onTick?.call(elapsedSeconds);
  }

  /// The highest fare the rider may offer. v0.18.6 (G4-E4): the zone's
  /// [raiseMaxFactor] × the booked fare, as the server checks it. ARCH-20:
  /// a snapshot without the booked fare keeps the ceiling it carries, so a
  /// raised offer plus a reload does not lift it; else the factor × the
  /// fare this search started at.
  double get maxOfferPrice {
    final booked = _snapshot?.bookedFareMinor;
    if (booked != null) {
      return Money(
        RaiseLimit.ceilingMinor(booked, _raiseMaxFactor),
        currency,
      ).major;
    }
    final minor = _snapshot?.maxOfferMinor;
    if (minor != null) return Money(minor, currency).major;
    final start = Money.fromLegacyMajor(
      _catalogPrice ?? currentPrice,
      currency,
    ).amountMinor;
    return Money(
      RaiseLimit.ceilingMinor(start, _raiseMaxFactor),
      currency,
    ).major;
  }

  /// v0.18.6 (G4-E4): false when not even one whole unit of the currency
  /// fits under [maxOfferPrice]; the raise card is then not shown at all.
  bool get canRaise =>
      Money.fromLegacyMajor(currentPrice, currency).amountMinor +
          Money.minorPerMajor(currency) <=
      Money.fromLegacyMajor(maxOfferPrice, currency).amountMinor;

  String get pickupAddress => _snapshot?.pickupAddress ?? '';
  double? get pickupLat => _snapshot?.pickupLat;
  double? get pickupLng => _snapshot?.pickupLng;
  SearchCopy get copy => noDriverFound
      ? noDriverFoundCopy
      : cancelQueued
      ? cancellingCopy
      // v0.18.39 §63 (rule-29 review): "No driver nearby" is never "busier than usual".
      : stillLooking || searchStep?.kind == 'no_driver_nearby'
      ? stillLookingCopy
      : SearchCopy.forElapsed(elapsedSeconds);

  static SearchCopy get cancellingCopy => SearchCopy(
    headline: L10n.current.findCancelling,
    subtitle: L10n.current.findCancelOffline,
  );

  /// v0.18.39 §63: no "busier than usual" once the server ended the ride.
  static SearchCopy get noDriverFoundCopy => SearchCopy(
    headline: L10n.current.termNoDriverAvailable,
    subtitle: L10n.current.termNoDriverAvailableBody,
  );

  static SearchCopy get stillLookingCopy => SearchCopy(
    headline: L10n.current.stillLooking,
    subtitle: L10n.current.stillLookingActive,
  );

  void startFrom({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    String currency = Money.defaultCurrency,
    required String paymentMethod,
    int walletAmountMinor = 0,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    DateTime? searchStartedAt,
    DateTime? createdAt,
    int? maxOfferMinor,
    int? bookedFareMinor,
    String? routePolyline,
    int moveraDiscountMinor = 0,
    required void Function(int elapsed) onTick,
    required void Function() onMatched,
    void Function(RideStatus status)? onTerminal,
    void Function(RideStatus status)? onCompleted,
    void Function()? onCancelRefused,
  }) {
    final now = DateTime.now();
    final session = ride;
    final rideId = session.rideId;
    start(
      snapshot: RideSnapshot(
        stops: stops,
        status: RideStatus.findingDriver,
        savedAt: now,
        createdAt: createdAt,
        // ARCH-3: a restored search keeps its own start, so the "still
        // looking" mark survives a reload.
        searchStartedAt: searchStartedAt ?? now,
        // ARCH-1: keep the server ordering the session already holds for
        // this ride, so every later snapshot save persists it.
        version: rideId == null ? null : session.authoritativeVersion,
        serverUpdatedAt: rideId == null
            ? null
            : session.authoritativeUpdatedAt?.toUtc(),
        categoryId: rideId == null ? null : session.bookedCategoryId,
        paymentMethodId: rideId == null ? null : session.bookedPaymentMethodId,
        // rider-u93: a ceiling the caller knows (the saved ride's, which a
        // route change updates) wins over the booking-time copy.
        maxOfferMinor: rideId == null
            ? null
            : maxOfferMinor ?? session.bookedMaxOfferMinor,
        // v0.18.6 (G4-E4): the booked fare the raise limit is counted from.
        bookedFareMinor: rideId == null
            ? null
            : bookedFareMinor ?? session.bookedFareMinor,
        pickupAddress: pickupAddress,
        destinationAddress: destinationAddress,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        destinationLat: destinationLat,
        destinationLng: destinationLng,
        rideType: rideType,
        price: price,
        currency: currency,
        paymentMethod: paymentMethod,
        rideId: ride.rideId,
        notes: notes,
        walletAmountMinor: walletAmountMinor,
        moveraDiscountMinor: moveraDiscountMinor,
        // v0.18.169 (contract.json#riderTripRouteLine): the trip view's
        // line, else the Google line of the quote this trip was booked on,
        // so every save keeps it for a reopen.
        routePolyline:
            routePolyline ??
            QuotedRoutes.encodedOf([
              LatLng(pickupLat, pickupLng),
              for (final stop in stops) LatLng(stop.latitude, stop.longitude),
              LatLng(destinationLat, destinationLng),
            ]),
      ),
      onTick: onTick,
      onMatched: onMatched,
      onTerminal: onTerminal,
      onCompleted: onCompleted,
      onCancelRefused: onCancelRefused,
    );
  }

  void start({
    int seconds = 12,
    required RideSnapshot snapshot,
    required void Function(int elapsed) onTick,
    required void Function() onMatched,
    void Function(RideStatus status)? onTerminal,
    void Function(RideStatus status)? onCompleted,
    void Function()? onCancelRefused,
  }) {
    if (_realtime is ApiRideRealtime &&
        snapshot.rideId?.trim().isNotEmpty != true) {
      throw StateError('Cannot search without a server rideId.');
    }
    active = this;
    _snapshot = snapshot;
    _catalogPrice = snapshot.price;
    _onMatched = onMatched;
    _onTerminal = onTerminal;
    _onCompleted = onCompleted;
    _onTick = onTick;
    _onCancelRefused = onCancelRefused;
    _assigned = false;
    _cancelled = false;
    _cancelInFlight = false;
    _cancelQueued = false;
    _queuedReasonId = null;
    _terminated = false;
    _disposed = false;
    _delayedLogged = false;
    _bumpDismissed = false;
    _bumpOpened = false;
    _priceUpdated = false;
    _editInFlight = false;
    _assignmentPending = false;
    _stillLooking = false;
    _stillLookingDismissed = false;
    _serverCheckInFlight = false;
    _gate.reset();
    _nearbyRequestEpoch += 1;
    _pickupUpdateEpoch += 1;
    _editEpoch += 1;
    _editRacedByCancel = null;
    // ARCH-3 / RIDE-5: elapsed counts from when this search started, not
    // from when this screen mounted, so a reload does not restart it.
    elapsedSeconds = _sinceSearchStart();
    timeoutLogs = 0;
    offerConfirmation = null;
    editFeedback = null;
    _lostRaiseMinor = null;
    matchedDriver = snapshot.driver;
    nearby = const [];
    if (ride.status != snapshot.status || ride.rideId != snapshot.rideId) {
      ride.backendReconcile(snapshot.status, id: snapshot.rideId);
    }
    _tick?.cancel();
    _sub?.cancel();
    _evaluatePhase();
    _onTick?.call(elapsedSeconds);
    _startTick();
    final rideId = snapshot.rideId ?? ride.rideId ?? 'ride';
    if (elapsedSeconds >= searchTimeout.inSeconds) {
      scheduleMicrotask(_reachSearchTimeout);
    }
    unawaited(_outboxSub?.cancel());
    _outboxSub = PendingCancelStore.outcomes.listen(_onOutboxOutcome);
    unawaited(_adoptQueuedCancel(snapshot.rideId));
    _sub = _realtime.subscribe(rideId).listen((event) {
      if (_disposed || _cancelled || _terminated) return;
      // A projection at sequence 0 (contract minimum: no realtime event
      // yet) carries no event to gate; the transport ordered it by version.
      if (event.sequence > 0) {
        final disposition = _gate.admit(
          eventId: event.eventId,
          tripId: event.tripId,
          sequence: event.sequence,
          kind: event.kind,
          // rider-32: a driver drop is not the end of the trip (contract
          // §3: the trip is back in `searching`), so it must not seal the
          // gate against the next driver's acceptance.
          isTerminalStatus:
              event.status.isTerminal &&
              event.status != RideStatus.cancelledByDriver,
        );
        if (!disposition.passes) return;
      }
      if (_cancelQueued && event.status == RideStatus.cancelledByRider) {
        // The queued cancel reached the server.
        unawaited(_confirmQueuedCancel());
        return;
      }
      // The server answers again and the ride is still searching: send the
      // queued cancel now (never for a ride a driver already accepted).
      if (_cancelQueued && event.status.isSearching) _flushQueuedCancel();
      // Deep-fix 2026-11-02: the admin's search step (its message, and
      // Keep waiting / Stop for keep_waiting) is shown while searching.
      // v0.18.152: a booked ride's projection carries its pickup time and
      // the server's cancel preview (a whole projection replaces it).
      if (event.bookedPickupAt case final at?) {
        bookedPickupAt = ServerClock.toDevice(at);
      }
      if (event.payload[wholeProjectionKey] == true) {
        cancelPreview = event.cancelPreview?.onDevice(ServerClock.toDevice);
      }
      _takePayment(event, ride);
      _takeEventPrice(event);
      if (event.searchStep case final step?
          when event.status.isSearching &&
              !_answeredSteps.contains(step.id) &&
              // v0.18.152 (bookedRideSeen.searchSeen.riderApp): a booked
              // ride never shows "No driver nearby" (its search ends at
              // pickup + 15 min with no_driver_found).
              !(booked && step.kind == 'no_driver_nearby')) {
        searchStep = step;
      }
      if (_assigned && event.status == RideStatus.driverAssigned) return;
      if (event.driver != null) matchedDriver = event.driver;

      final accepted = ride.backendReconcile(
        event.status,
        id: event.tripId,
        version: event.version ?? event.sequence,
        updatedAt: event.serverTime ?? event.occurredAt,
      );
      if (!accepted && event.status != ride.status) return;

      if (event.status == RideStatus.cancelledByDriver) {
        // rider-32: a driver who accepted and dropped the ride is a
        // reversible dispatch event; the server trip is searching again.
        // Once Waiting owns the ride it handles the drop and comes back
        // here with the result; before that (a match deferred behind an
        // edit or a cancel answer) the search simply goes on.
        if (!_assigned) _backToSearching(event.tripId);
        return;
      }
      if (event.status.isTerminal) {
        unawaited(_completeTerminal(event.status));
        return;
      }
      // 2026-11-27 (stuck Finding): a trip accepted and finished while the
      // app was in the background shows up here already completed. Finding
      // leaves for Ride completed; it is not a cancel.
      if (event.status.isCompletedSurface) {
        if (!_assigned) unawaited(_completeCompleted(event.status));
        return;
      }
      if (event.status == RideStatus.driverAssigned || event.status.isMatched) {
        _completeAssigned();
      }
    });
    _loadNearby(rideId);
    installMatchingQaHooks(
      hold: () {
        final realtime = _realtime;
        if (AppEnv.demoBinary && realtime is MockRideRealtime) {
          realtime.holdAssignment();
        }
      },
      assign: () {
        final realtime = _realtime;
        if (AppEnv.demoBinary && realtime is MockRideRealtime) {
          realtime.assignNow();
        }
      },
      advance: debugAdvance,
    );
    _reportQa();
  }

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

  void debugAdvance(int seconds) {
    if (_disposed || _assigned || _cancelled || _terminated) return;
    elapsedSeconds += seconds;
    _evaluatePhase();
    _afterElapsed(seconds);
    _onTick?.call(elapsedSeconds);
    _reportQa();
  }

  void _reachSearchTimeout() {
    if (_stillLooking ||
        _assigned ||
        _assignmentPending ||
        _cancelled ||
        _terminated ||
        _disposed) {
      return;
    }
    _stillLooking = true;
    AppLog.info(
      'ride.finding.still_looking',
      extra: {'rideId': _snapshot?.rideId, 'elapsed': elapsedSeconds},
    );
    _onTick?.call(elapsedSeconds);
    _reportQa();
    unawaited(checkServerSearchState());
  }

  /// "Keep searching": hides the still-looking card. The search and the
  /// periodic server check go on.
  void keepSearching() {
    if (!stillLooking) return;
    _stillLookingDismissed = true;
    _onTick?.call(elapsedSeconds);
    _reportQa();
  }

  /// ARCH-3: asks the server (GET /rides/{id}) where the search stands.
  /// Only the server ends it: "no driver found" / expired is shown when the
  /// server says so; a driver the server already assigned moves the rider
  /// on. Anything else, or no answer, keeps the search going.
  Future<void> checkServerSearchState() async {
    if (_serverCheckInFlight ||
        _assigned ||
        _assignmentPending ||
        _cancelled ||
        _cancelInFlight ||
        _terminated ||
        _disposed) {
      return;
    }
    final id = (_snapshot?.rideId ?? ride.rideId)?.trim();
    if (id == null || id.isEmpty) return;
    _serverCheckInFlight = true;
    try {
      final json = await api.get('/api/v1/rides/$id');
      if (_assigned ||
          _cancelled ||
          _cancelInFlight ||
          _terminated ||
          _disposed) {
        return;
      }
      final raw = tripProjectionOf(json);
      if (raw == null || tripIdOf(raw) != id) return;
      final found = TripPrice.read(raw, currency: currency);
      final at = RideStatusWire.fromProjection(raw);
      if (found != null && at != null && found.shownAt(at)) {
        await _takePrice(found);
        ride.observeProjectionVersion(id, found.version);
        _onTick?.call(elapsedSeconds);
      }
      // ARCH-10 / contract v0.3.0: the one wire parser (`expired` means
      // what it means everywhere: no driver found).
      final status = RideStatusWire.fromProjection(raw);
      if (status == null || status.isSearching) return;
      // rider-u95: the rider's own queued cancel landed. A restore can ask
      // before the outbox entry is adopted, so the outbox is read here too.
      if (status == RideStatus.cancelledByRider &&
          await _adoptCancelThatLanded(id)) {
        _realtime.unsubscribe();
        await _confirmQueuedCancel();
        return;
      }
      if (_cancelled || _terminated || _disposed) return;
      final version = (raw['version'] as num?)?.toInt();
      final updatedAt = raw['updatedAt'] is String
          ? DateTime.tryParse(raw['updatedAt'] as String)
          : null;
      final accepted = ride.backendReconcile(
        status,
        id: id,
        version: version,
        updatedAt: updatedAt,
      );
      if (!accepted && ride.status != status) return;
      if (status.isTerminal) {
        _realtime.unsubscribe();
        await _completeTerminal(status);
        return;
      }
      // 2026-11-27 (stuck Finding): completed while the app was away.
      if (status.isCompletedSurface) {
        _realtime.unsubscribe();
        await _completeCompleted(status);
        return;
      }
      if (status.isMatched) {
        final driver = raw['driver'];
        if (driver is Map) {
          matchedDriver =
              MatchedDriver.fromJson(Map<String, dynamic>.from(driver)) ??
              matchedDriver;
        }
        _completeAssigned();
      }
    } catch (error) {
      AppLog.warning(
        'ride.finding.server_check_failed',
        extra: {'rideId': id, 'error': error.toString()},
      );
    } finally {
      _serverCheckInFlight = false;
    }
  }

  /// The stored snapshot of [rideId] (the session's ride when null), or
  /// null when the store holds another ride or none. It carries what other
  /// screens saved meanwhile, such as a route change made on Waiting.
  Future<RideSnapshot?> storedRide({String? rideId}) async {
    final id = (rideId ?? ownedRideId ?? ride.rideId)?.trim();
    if (id == null || id.isEmpty) return null;
    try {
      final stored = await _store.read();
      return stored?.rideId?.trim() == id ? stored : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> updatePickup({
    required String address,
    required double latitude,
    required double longitude,
  }) async {
    final snapshot = _snapshot;
    final id = snapshot?.rideId ?? ride.rideId;
    if (snapshot == null || id == null) return false;
    final editToken = _beginEdit();
    if (editToken == null) {
      editFeedback = _assigned || _assignmentPending
          ? L10n.current.editPickupTooLate
          : L10n.current.editPickupFailed;
      _onTick?.call(elapsedSeconds);
      return false;
    }
    editFeedback = null;
    _onTick?.call(elapsedSeconds);
    final updateEpoch = ++_pickupUpdateEpoch;
    final intent = jsonEncode({
      'rideId': id,
      'pickupAddress': address,
      'pickupLat': latitude,
      'pickupLng': longitude,
    });
    try {
      // R-O2: changed on the trip this search last saw.
      final version = _pickupMutation.versionFor(
        intent,
        ride.projectionVersionOf(id),
      );
      final response = await api.patch(
        '/api/v1/rides/$id',
        body: {
          'pickupAddress': address,
          'pickupLat': latitude,
          'pickupLng': longitude,
          'expectedVersion': ?version,
        },
        idempotencyKey: _pickupMutation.keyFor(intent),
      );
      _pickupMutation.succeeded(intent);
      ride.observeProjection(response);
      if (_editInvalid(editToken) || updateEpoch != _pickupUpdateEpoch) {
        return false;
      }
      final updated = (_snapshot ?? snapshot).copyWith(
        status: ride.status,
        savedAt: DateTime.now(),
        pickupAddress: address,
        pickupLat: latitude,
        pickupLng: longitude,
      );
      _snapshot = updated;
      await _store.save(updated);
      if (_editInvalid(editToken) || updateEpoch != _pickupUpdateEpoch) {
        return false;
      }
      if (!_assignmentPending && !_assigned) {
        await _loadNearby(id);
      }
      if (_editInvalid(editToken) || updateEpoch != _pickupUpdateEpoch) {
        return false;
      }
      editFeedback = L10n.current.pickupUpdated;
      _onTick?.call(elapsedSeconds);
      _reportQa();
      return true;
    } catch (error) {
      editFeedback = _staleEdit(error, _pickupMutation)
          ? rideJustChangedMessage
          : L10n.current.editPickupFailed;
      _onTick?.call(elapsedSeconds);
      _reportQa();
      return false;
    } finally {
      _finishEdit(editToken);
    }
  }

  /// Adopts a route change that [RouteChangeController] already applied and
  /// saved, so the price, pickup, destination and stops stay in sync here.
  void adoptRouteChange(RideSnapshot updated) {
    if (_cancelled || _terminated || _disposed) return;
    _snapshot = updated;
    _catalogPrice = updated.price;
    final id = updated.rideId;
    if (id != null && !_assignmentPending && !_assigned) {
      unawaited(_loadNearby(id));
    }
    _onTick?.call(elapsedSeconds);
    _reportQa();
  }

  /// Raises the offer by [kr] whole units of the trip's [currency]
  /// (kronor, euros, dinars).
  Future<bool> confirmPriceIncrease(int kr) {
    if (kr <= 0) return Future.value(false);
    return confirmPriceIncreaseBy(Money.fromLegacyMajor(kr, currency));
  }

  /// Raises the offer by [increase], in the trip's [currency] (a raise in
  /// another currency is refused here, never converted).
  Future<bool> confirmPriceIncreaseBy(Money increase) => _raisePrice(increase);

  /// v0.18.6 (G4-E4): `400 invalid_request` with reason `raise_too_high`.
  static bool _raiseTooHigh(Object error) =>
      error is ApiError && error.detail == RaiseLimit.tooHighReason;

  /// Called when the server refused a raise as above the zone's limit, so
  /// the screen reads the zone's config (and its limit) again.
  void Function()? onRaiseLimitRefused;

  void dismissPriceBump() {
    if (_terminated) return;
    _bumpDismissed = true;
    _bumpOpened = false;
    _onTick?.call(elapsedSeconds);
    _reportQa();
  }

  /// Cancels the search, server first (CODE-3 / RIDE-4).
  ///
  /// The intent goes into the pending-cancel outbox with one idempotency key
  /// before the request is sent, then the server is asked (one in-session
  /// retry, same key). Only its answer commits the cancel locally:
  /// - confirmed (or 404, nothing left to cancel): cancelled, archived to
  ///   History and the snapshot cleared, so a reload lands on Home;
  /// - unreachable: nothing is committed (RC-03). The outbox entry stays
  ///   so the next reconnect or launch retries it, and the search keeps
  ///   listening and shows "Cancelling…" until the server's answer commits
  ///   the cancel or a driver who accepted first moves the rider on;
  /// - 409 "driver already accepted" (or 410/422): nothing is committed. The
  ///   search keeps listening and resyncs, so a match that raced the cancel
  ///   moves the rider to the matched screen.
  ///
  /// [reasonId], picked before the cancel, goes in its body; one picked
  /// afterwards is sent with [sendCancelReason].
  ///
  /// [feeShown]: the fee the rider was shown (a booked ride's); null = free.
  Future<SearchCancelResult> cancelSearch({
    String? reasonId,
    Money? feeShown,
  }) async {
    if (_cancelled ||
        _cancelInFlight ||
        _terminated ||
        _disposed ||
        _assigned) {
      return SearchCancelResult.ignored;
    }
    _cancelInFlight = true;
    _editRacedByCancel = _editInFlight ? _editEpoch : null;
    _editEpoch += 1;
    _nearbyRequestEpoch += 1;
    _pickupUpdateEpoch += 1;
    _tick?.cancel();
    _tick = null;
    _reportQa();
    final id = (_snapshot?.rideId ?? ride.rideId)?.trim();
    SearchCancelResult result;
    if (id == null || id.isEmpty) {
      AppLog.warning(
        'ride.cancel.local_only_no_ride_id',
        extra: {'status': ride.status.name},
      );
      result = SearchCancelResult.confirmed;
    } else {
      result = await _requestServerCancel(
        id,
        reasonId: reasonId,
        feeShown: feeShown,
      );
    }
    if (result == SearchCancelResult.confirmed) {
      await _commitCancelled(reasonId: reasonId);
      return result;
    }
    if (result == SearchCancelResult.queued) {
      // RC-03: not committed. The ride stays live and this search keeps
      // listening until the server confirms the cancel or a match arrives.
      _cancelInFlight = false;
      _cancelQueued = true;
      _queuedReasonId = reasonId ?? _queuedReasonId;
      AppLog.info('ride.cancel.queued', extra: {'rideId': id});
      if (_disposed || _terminated) return result;
      if (_assignmentPending && !_editInFlight) {
        _completeAssigned();
      }
      _onTick?.call(elapsedSeconds);
      _reportQa();
      return result;
    }

    // Refused: the ride is not ours to cancel any more. Pick up where the
    // search was, let a match that arrived meanwhile through, and ask the
    // transport for the server's current state in case it did not.
    _cancelInFlight = false;
    AppLog.info(
      'ride.cancel.refused',
      extra: {'rideId': id, 'result': result.name},
    );
    if (_disposed || _terminated) return result;
    // 2026-11-27 (stuck Finding): the server refused because the trip is
    // already completed or matched. Leave Finding for the right screen;
    // never search again.
    if (!_assigned && ride.status.isCompletedSurface) {
      unawaited(_completeCompleted(ride.status));
      _reportQa();
      return result;
    }
    if (_assignmentPending && !_editInFlight) {
      _assignmentPending = false;
      _completeAssigned();
    } else if (!_assigned && ride.status.isMatched) {
      _completeAssigned();
    } else if (!_assigned) {
      _startTick();
    }
    if (id != null && !_assigned && !_assignmentPending) {
      // 2026-11-27: and ask the server directly, so a completed or matched
      // trip the transport does not bring moves the rider on.
      unawaited(checkServerSearchState());
      unawaited(
        _realtime.reconnectAndResync(id).catchError((Object error) {
          AppLog.warning(
            'ride.cancel.resync_failed',
            extra: {'rideId': id, 'error': error.toString()},
          );
        }),
      );
    }
    _onTick?.call(elapsedSeconds);
    _reportQa();
    return result;
  }

  /// Drops [id]'s outbox entry; a storage failure does not undo the
  /// server's answer.
  static Future<void> _forgetOutboxEntry(String id) async {
    try {
      await PendingCancelStore.remove(id);
    } catch (error) {
      AppLog.warning(
        'ride.cancel.outbox_remove_failed',
        extra: {'rideId': id, 'error': error.toString()},
      );
    }
  }

  void _onOutboxOutcome(PendingCancelOutcome outcome) {
    if (!_cancelQueued ||
        _cancelled ||
        _terminated ||
        _disposed ||
        outcome.rideId != ownedRideId) {
      return;
    }
    switch (outcome.result) {
      case PendingCancelResult.sent:
      case PendingCancelResult.gone:
        unawaited(_confirmQueuedCancel());
      case PendingCancelResult.ended:
        // rider-r4-24: the server closed the search itself (no driver
        // found, cancelled by Movera...). File and show it that way, not
        // as the rider's cancel: nothing of theirs was sent.
        _cancelQueued = false;
        final endedAs = outcome.endedAs;
        if (endedAs != null && endedAs.isTerminal) {
          unawaited(_completeTerminal(endedAs));
        } else {
          // How it ended is unknown here: read it from the server.
          unawaited(
            resync().catchError((Object error) {
              AppLog.warning(
                'ride.cancel.resync_failed',
                extra: {'rideId': ownedRideId, 'error': error.toString()},
              );
            }),
          );
        }
      case PendingCancelResult.refused:
      case PendingCancelResult.stale:
      case PendingCancelResult.askAgain:
        // The server kept the ride (a driver accepted first), or the trip
        // moved on before the queued cancel could be sent (R-O2). Pick the
        // search back up; the match arrives on realtime.
        _cancelQueued = false;
        _lastRefusalStale = outcome.result == PendingCancelResult.stale;
        _lastRefusalAsksAgain = outcome.result == PendingCancelResult.askAgain;
        _onCancelRefused?.call();
        final id = ownedRideId;
        if (_assignmentPending && !_editInFlight) {
          _completeAssigned();
        } else if (!_assigned) {
          _startTick();
          if (id != null) {
            unawaited(
              _realtime.reconnectAndResync(id).catchError((Object error) {
                AppLog.warning(
                  'ride.cancel.resync_failed',
                  extra: {'rideId': id, 'error': error.toString()},
                );
              }),
            );
          }
        }
        _onTick?.call(elapsedSeconds);
        _reportQa();
    }
  }

  Future<void> _commitCancelled({String? reasonId}) async {
    _cancelled = true;
    _cancelInFlight = false;
    _assignmentPending = false;
    _editEpoch += 1;
    _nearbyRequestEpoch += 1;
    _pickupUpdateEpoch += 1;
    _onMatched = null;
    _tick?.cancel();
    _tick = null;
    _sub?.cancel();
    _sub = null;
    Analytics.rideCancelled(rideId: ride.rideId);
    if (reasonId != null) {
      AppLog.info(
        'ride.cancelled',
        extra: {'reason': reasonId, 'rideId': ride.rideId},
      );
    }
    if (!ride.status.isTerminal) {
      ride.localTransition(RideStatus.cancelledByRider);
    }
    await OnDemandRideHistoryStore.archiveCancelledThenClear(
      snapshot: _snapshot,
      reasonId: reasonId,
    );
    _realtime.cancelRide();
    _reportQa();
  }

  /// Sends the rider's optional reason for a cancel that is already
  /// committed. Best effort: it updates the History record, rides along
  /// with a cancel still queued in the outbox, or is posted to
  /// `POST /trips/{id}/cancel-reason` (contract v0.4.4, owner decision 6).
  /// A failed post is only logged, never queued. It never changes the
  /// ride's state.
  Future<void> sendCancelReason(String reasonId) async {
    if (!_cancelled) return;
    final snapshot = _snapshot;
    final id = (snapshot?.rideId ?? ride.rideId)?.trim();
    AppLog.info('ride.cancelled', extra: {'reason': reasonId, 'rideId': id});
    if (id == null || id.isEmpty) return;
    if (snapshot != null) {
      try {
        final writer = _historyArchiveWriter;
        if (writer != null) {
          await writer(snapshot, RideStatus.cancelledByRider, reasonId);
        } else {
          await OnDemandRideHistoryStore.archive(
            snapshot,
            terminalStatus: RideStatus.cancelledByRider,
            cancellationReason: reasonId,
          );
        }
      } catch (error) {
        AppLog.warning(
          'ride.history.cancel_reason_failed',
          extra: {'rideId': id, 'error': error.toString()},
        );
      }
    }
    if (await PendingCancelStore.attachReason(id, reasonId)) return;
    final intent = jsonEncode({'rideId': id, 'reasonId': reasonId});
    try {
      // Not a second /cancel (409 invalid_transition on a cancelled trip):
      // its own command, which takes no expectedVersion.
      await api.post(
        '/api/v1/trips/$id/cancel-reason',
        body: CancelReasonCodes.riderReasonBody(reasonId),
        idempotencyKey: _reasonMutation.keyFor(intent),
      );
      _reasonMutation.succeeded(intent);
    } catch (error) {
      AppLog.warning(
        'ride.cancel.reason_failed',
        extra: {'rideId': id, 'error': error.toString()},
      );
    }
  }

  static Future<Map<String, PendingCancelResult>>? _flushInFlight;

  /// rider-u68: bumped by [abandonPendingCancelFlush]. A flush that began
  /// under an older value belongs to a session that is over: it writes
  /// nothing more to the outbox and sends nothing more.
  static int _flushSession = 0;

  /// The rider signed out (the wipe is about to drop the outbox): a flush
  /// still running for them stops at its next step, and the next flush
  /// starts fresh instead of joining it.
  static void abandonPendingCancelFlush() {
    _flushSession += 1;
    _flushInFlight = null;
  }

  static StreamSubscription<RealtimeState>? _reconnectFlush;
  static StreamSubscription<void>? _resyncFlush;

  /// Retries any ride cancellations that were never acknowledged. Called at
  /// app start, after [AppScope] is composed, and again whenever the shared
  /// realtime connection comes back (D-020: previously cold start only).
  ///
  /// Each entry is retried with its own persisted idempotency key and its
  /// own command (`cancel` or `end-early`, RC-02). Entries the server
  /// permanently rejects leave the outbox rather than being retried forever;
  /// a refusal for a ride that is still live is reported as
  /// [PendingCancelResult.refused] (RC-03), never dropped silently. The
  /// result maps each ride the server answered to what it said; every
  /// answer is also reported on [PendingCancelStore.outcomes].
  static Future<Map<String, PendingCancelResult>> flushPendingCancels({
    ApiClient? api,
  }) {
    if (api == null) {
      watchReconnectForPendingCancels(AppScope.instance.realtime);
    }
    final inFlight = _flushInFlight;
    if (inFlight != null) return inFlight;
    final run = _flushPendingCancels(api ?? AppScope.instance.api);
    _flushInFlight = run;
    return run.whenComplete(() {
      if (identical(_flushInFlight, run)) _flushInFlight = null;
    });
  }

  /// Flushes the outbox every time [connection] returns to connected after
  /// having been down, and after a resync that was answered on a line that
  /// never was. Installing it again replaces the previous watcher.
  static void watchReconnectForPendingCancels(
    RealtimeConnection connection, {
    ApiClient? api,
  }) {
    unawaited(_reconnectFlush?.cancel());
    unawaited(_resyncFlush?.cancel());
    void flush() =>
        unawaited(flushPendingCancels(api: api ?? AppScope.instance.api));
    _resyncFlush = connection.resyncs.listen((_) => flush());
    var wasDown = connection.state != RealtimeState.connected;
    _reconnectFlush = connection.states.listen((state) {
      if (state == RealtimeState.connected) {
        if (wasDown) {
          wasDown = false;
          flush();
        }
      } else if (state == RealtimeState.failed ||
          state == RealtimeState.disconnected ||
          state == RealtimeState.reconnecting) {
        wasDown = true;
      }
    });
  }

  @visibleForTesting
  static Future<void> debugStopReconnectFlush() async {
    await _reconnectFlush?.cancel();
    _reconnectFlush = null;
    await _resyncFlush?.cancel();
    _resyncFlush = null;
  }

  Future<void> resync() async {
    final id = _snapshot?.rideId;
    if (id == null || _cancelled || _terminated || _disposed) return;
    await _realtime.reconnectAndResync(id);
  }

  Map<String, dynamic> qaSnapshot() => {
    'elapsed': elapsedSeconds,
    'delayed': isDelayed,
    'bumpVisible': showPriceBump,
    'price': currentPrice,
    'priceUpdated': _priceUpdated,
    'headline': copy.headline,
    'rideId': _snapshot?.rideId ?? ride.rideId,
    'assigned': _assigned,
    'assignmentPending': _assignmentPending,
    'editInFlight': _editInFlight,
    'editFeedback': editFeedback,
    'terminated': _terminated,
    'cancelInFlight': _cancelInFlight,
    'cancelled': _cancelled,
    'cancelQueued': cancelQueued,
    'stillLooking': stillLooking,
    'status': ride.status.name,
    'offerConfirmation': offerConfirmation,
    'nearby': nearby.length,
    'pickupAddress': _snapshot?.pickupAddress,
    'pickupLat': _snapshot?.pickupLat,
    'pickupLng': _snapshot?.pickupLng,
  };

  void _reportQa() {
    reportSearchSnapshot(jsonEncode(qaSnapshot()));
  }

  void dispose() {
    _disposed = true;
    _assignmentPending = false;
    _editEpoch += 1;
    _nearbyRequestEpoch += 1;
    _pickupUpdateEpoch += 1;
    if (identical(active, this)) active = null;
    _tick?.cancel();
    _sub?.cancel();
    unawaited(_outboxSub?.cancel());
    _outboxSub = null;
    if (!_assigned) _realtime.unsubscribe();
  }
}
