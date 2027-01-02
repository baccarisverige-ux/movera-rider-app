import 'dart:async';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/cancel_fee.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/finding_driver/application/cancel_send_guard.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_dispatch.dart';
import 'package:movera_rider/features/reservations/domain/reservation_policy.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/domain/reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/scheduled_ride_rules.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';

class ReservationController extends ChangeNotifier {
  ReservationController({
    ReservationRepository? store,
    DateTime Function()? clock,
    AppEnv environment = AppEnv.current,
    ReservationDispatch? mockDispatch,
    ScheduledRideRulesSource? rulesSource,
    ScheduledRideRules rules = ScheduledRideRules.defaults,
    RiderAppConfig? config,
    Future<RiderAppConfig> Function()? configLoader,
  }) : _store = store ?? LocalReservationRepository(),
       _clock = clock ?? DateTime.now,
       _environment = environment,
       _mockDispatch = mockDispatch,
       _rulesSource = rulesSource,
       _rules = rules,
       _config = config,
       _configLoader = configLoader;

  final ReservationRepository _store;
  final DateTime Function() _clock;
  final AppEnv _environment;

  /// Admin-set rider rules for scheduled rides (free-cancel window, late
  /// fee, when the driver shows). Defaults until [refreshRules] reads them.
  final ScheduledRideRulesSource? _rulesSource;
  ScheduledRideRules _rules;

  /// The zone's rider config (CONTRACT.md §6). Its reservation cancel fees
  /// are per category (X3) and take precedence over [_rules]' single fee.
  RiderAppConfig? _config;
  final Future<RiderAppConfig> Function()? _configLoader;

  /// Simulated dispatch (Batch 10 Phase 109). Composed in `di.dart` only for
  /// mock-transport builds, and additionally ignored here unless the
  /// environment allows mock transport, so a backend build can never
  /// self-assign a driver even if one were passed by mistake. When null the
  /// lifecycle is exactly the pre-Phase-109 one.
  final ReservationDispatch? _mockDispatch;

  ReservationDispatch? get _dispatch =>
      _environment.allowsMockTransport ? _mockDispatch : null;

  // Phase 134: create/update/cancel had no in-flight tracking, so a rapid
  // double-tap (or two independent callers) could race two store mutations
  // against the same reservation. Concurrent calls are coalesced onto the
  // same in-flight Future instead of issuing a second mutation - callers
  // still get a real Reservation back, just the already-in-flight one's
  // result, rather than being silently dropped.
  Future<Reservation>? _pendingCreate;
  final Map<String, Future<Reservation>> _pendingUpdateByReservationId = {};
  final Map<String, Future<Reservation>> _pendingCancelByReservationId = {};
  // Note: update and cancel are tracked separately, since a concurrent
  // update-then-cancel (or vice versa) on the same reservation are distinct
  // operations, not a double-tap of the same one.

  bool get usesMockDriverAssignment => _environment.allowsMockTransport;

  List<Reservation> get all => _store.cached;

  ReservationPolicy get policy => _store.policy;

  ScheduledRideRules get rules => _rules;

  /// Reads the current rules. When they cannot be read, the ones already
  /// held stay in force.
  Future<void> refreshRules() async {
    await _refreshConfig();
    final source = _rulesSource;
    if (source == null) return;
    try {
      final next = await source.fetch();
      if (next == null) return;
      _rulesServed = true;
      if (next == _rules) return;
      _rules = next;
      notifyListeners();
    } catch (error, stackTrace) {
      AppLog.error(
        'reservation.rules.refresh_failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _refreshConfig() async {
    final loader = _configLoader;
    if (loader == null) return;
    try {
      final next = await loader();
      if (identical(next, _config)) return;
      _config = next;
      notifyListeners();
    } catch (error, stackTrace) {
      AppLog.error(
        'reservation.config.refresh_failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// What cancelling [ride] costs the rider right now: the zone's rule for
  /// the ride's category when the config has one (X3), else [rules].
  ReservationCancelTerms cancelTermsFor(Reservation ride, {DateTime? now}) {
    final rule = _configFor(ride.currency)?.reservationFeeFor(ride.categoryId);
    return _rules.cancelTermsFor(
      ride,
      now ?? _clock(),
      // Owner 2026-11-10 (R10 #3 "Server values only"): on a live build,
      // before the server's rules are read and without a server fee row,
      // the built-in default fee is never charged: no fee line.
      categoryRule:
          rule ??
          (LiveDataOnly.on && !_rulesServed
              ? FeeRule(
                  freeMin: _rules.freeCancelMinutesBeforePickup,
                  type: FeeType.fixed,
                  value: 0,
                )
              : null),
    );
  }

  /// Whether [_rules] were read from a rules source (the server) at least once.
  bool _rulesServed = false;

  /// Q7: the config of the ride's own zone: the loaded one when it is in
  /// the ride's currency, else the seed of the zone with that currency.
  /// Never a rule in another currency.
  RiderAppConfig? _configFor(String currency) {
    final config = _config;
    if (config != null && config.currency == currency) return config;
    // Without a loaded config a kronor ride keeps the single rule, as before.
    if (config == null && currency == Money.defaultCurrency) return null;
    // L-a R1/R3: a live build has no sample rules.
    if (LiveDataOnly.on) return null;
    return SeedRiderConfigRepository.seedForCurrency(currency);
  }

  /// Whether the rider sees [ride]'s driver: from the moment a driver
  /// accepts, or only once on the way when admin turned that off.
  bool showsDriverOf(Reservation ride) => _rules.showsDriverOf(ride);

  /// rider-u113: next pickup first (the store keeps booking order, newest
  /// booked first), as the Home chrono shows them.
  List<Reservation> upcoming() =>
      _store.cached.where((item) => item.status.isUpcoming).toList()
        ..sort((a, b) => a.scheduledPickupAt.compareTo(b.scheduledPickupAt));

  List<Reservation> completed() =>
      _store.cached.where((item) => item.status.isCompleted).toList();

  List<Reservation> cancelled() =>
      _store.cached.where((item) => item.status.isCancelled).toList();

  /// rider-u166: the completion screen reads its driver, receipt and tip
  /// currency from LastCompletedRide, which only Book Now rides wrote, so a
  /// finished reservation showed the previous Book Now ride. This makes the
  /// reservation [ride] the ride that screen describes.
  static void rememberCompleted(
    Reservation ride, {
    MatchedDriver? driver,
    RideNotes notes = RideNotes.empty,
  }) {
    // Stockholm when the place has no coordinates, as on the live screen.
    const fallbackLat = 59.3293;
    const fallbackLng = 18.0686;
    LastCompletedRide.remember(
      RideSnapshot(
        status: RideStatus.tripCompleted,
        savedAt: DateTime.now(),
        pickupAddress: ride.pickup.label,
        destinationAddress: ride.destination.label,
        pickupLat: ride.pickup.lat ?? fallbackLat,
        pickupLng: ride.pickup.lng ?? fallbackLng,
        destinationLat: ride.destination.lat ?? fallbackLat,
        destinationLng: ride.destination.lng ?? fallbackLng,
        rideType: ride.categoryName,
        categoryId: ride.categoryId,
        price: ride.price,
        moveraDiscountMinor: ride.moveraDiscountMinor,
        currency: ride.currency,
        paymentMethod: ride.paymentMethod,
        rideId: ride.reservationId,
        notes: notes,
        driver: driver,
      ),
      charged: ride.chargedFare,
      endedEarly: ride.endedEarly,
    );
  }

  Reservation? byId(String reservationId) {
    for (final item in _store.cached) {
      if (item.reservationId == reservationId) return item;
    }
    return null;
  }

  /// Reads the store again and tells the listeners when the list is not
  /// the one they already show. A read that changes nothing notifies
  /// nobody: every `rider_trip_changed` event and every resume reads the
  /// booked list ([refresh]), and each notify made Home's "Your month"
  /// read the whole trip history again (Test Lab, repeated reads).
  /// [always]: notify also for an unchanged list (a realtime resync, whose
  /// subscribers are sent the current state again).
  Future<void> hydrate({bool always = false}) async {
    final before = _shown();
    await _store.hydrate();
    if (always || _shown() != before) notifyListeners();
  }

  /// Everything a screen can show of the list, in its order: every field
  /// of every reservation (the stored form, plus the cancel preview, which
  /// is not stored).
  String _shown() => jsonEncode([
    for (final ride in _store.cached)
      [
        ride.toJson(),
        if (ride.cancelPreview case final preview?)
          [
            preview.feeNow.toJson(),
            preview.kind.name,
            preview.freeUntil?.toIso8601String(),
            preview.feeAfterFree?.toJson(),
            preview.kindAfterFree?.name,
          ],
      ],
  ]);

  /// Whether the booked rides are the server's (a server build).
  bool get serverBacked => _store is ServerBackedRepository;

  Future<void>? _refreshing;

  /// How long after a read of the booked rides ended the next one waits
  /// ([refresh]).
  static const refreshQuiet = Duration(seconds: 5);

  /// When the last read of [refresh] ended; null before the first.
  DateTime? _refreshEnded;

  /// The calls of [refresh] waiting for the one trailing read, and the
  /// timer that starts it.
  Completer<void>? _trailing;
  Timer? _trailingTimer;

  /// A `now` call came while a read was out: the next read starts when
  /// that one ends, not at the end of the window.
  bool _readNext = false;
  bool _disposed = false;

  /// SUP3-R1 (contract bookedRideSeen.riderTripEvent: "reads ... (and its
  /// Upcoming list) again on it"): reads the server's booked rides again
  /// (Upcoming and the Home chrono). Called on rider_trip_changed, on
  /// resume, after sign-in and when Home shows the chrono (never on Home's
  /// 8 s check, Rule 33). Never throws;
  /// the list kept stays when the read fails. Nothing to do on a
  /// device-only build.
  ///
  /// Test Lab run 39: a call less than [refreshQuiet] after the last read
  /// ended does not read at once (a phone call sends three
  /// `rider_trip_changed` in a row; a resume reads on start and again when
  /// the stream is back). ONE trailing read runs at the end of that window
  /// and every call in between gets its future, so no hint is lost and an
  /// awaited call completes after a read that started after it. A call
  /// while a read is out is a hint that read may have missed: it waits for
  /// the trailing read too. [now]: read at once (the rider is waiting on
  /// the answer, or the rider changed); while a read is out, as soon as it
  /// ends.
  Future<void> refresh({bool now = false}) {
    if (!serverBacked) return Future<void>.value();
    if (_refreshing != null) {
      // The read out started before this call: the server may have
      // changed since (this call is the hint about it). It is answered by
      // the next read: the trailing one, or with [now] one that starts as
      // soon as the read out ends. Never two reads at once.
      if (now) _readNext = true;
      return (_trailing ??= Completer<void>()).future;
    }
    final ended = _refreshEnded;
    final wait = ended == null
        ? Duration.zero
        : refreshQuiet - _clock().difference(ended);
    // A clock set back (a negative time since the read) is not a reason
    // to wait longer than the window.
    if (now || wait <= Duration.zero || wait > refreshQuiet) return _read();
    final trailing = _trailing ??= Completer<void>();
    _trailingTimer ??= Timer(wait, _read);
    return trailing.future;
  }

  /// Reads now. The calls waiting for the trailing read are answered by
  /// this one: it starts after them.
  Future<void> _read() {
    _trailingTimer?.cancel();
    _trailingTimer = null;
    final waiting = _trailing;
    _trailing = null;
    _readNext = false;
    final read = _refreshNow().whenComplete(() {
      _refreshing = null;
      _refreshEnded = _clock();
      waiting?.complete();
      // Calls that came while this read was out.
      if (_trailing == null || _disposed) return;
      if (_readNext) {
        _read();
      } else {
        _trailingTimer ??= Timer(refreshQuiet, _read);
      }
    });
    return _refreshing = read;
  }

  Future<void> _refreshNow() async {
    try {
      await hydrate();
    } catch (error) {
      AppLog.warning(
        'reservation.refresh_failed',
        extra: {'error': error.runtimeType.toString()},
      );
    }
  }

  /// Forgets the signed-out rider's reservations in memory. A simulated trip
  /// still running stops at its next step, since its ride is gone.
  void clearLocal() {
    _store.clearLocal();
    notifyListeners();
  }

  Future<Reservation> create(ReservationDraft draft) {
    final pending = _pendingCreate;
    if (pending != null) return pending;
    final future = _createNow(draft);
    _pendingCreate = future;
    // The caller gets the error from [future]; the cleanup's own copy of it
    // must not surface again as an uncaught error.
    future.whenComplete(() => _pendingCreate = null).ignore();
    return future;
  }

  Future<Reservation> _createNow(ReservationDraft draft) async {
    final Reservation created;
    try {
      created = await _store.createReservation(draft);
    } on SameRideBookedException {
      // L-LATER-DOUBLE: the same later ride is booked already (the list
      // has it). The guest stays: the rider may book one more car for them,
      // or close the popup and book again (#911). "View booked ride" or
      // leaving the booking flow forgets the guest.
      notifyListeners();
      rethrow;
    } on EarlierRideBookedException {
      // An earlier try is booked after all: it is in the list now, and the
      // next booking starts as Me.
      GuestRiderDraft.instance.clear();
      notifyListeners();
      rethrow;
    }
    // Guest booking R6/R7: the booked ride keeps its guest in memory; the
    // draft is forgotten so the next booking starts as Me.
    if (draft.guestName != null) {
      GuestNames.instance.remember(created.reservationId, draft.guestName);
      GuestRiderDraft.instance.clear();
    }
    notifyListeners();
    return created;
  }

  Future<Reservation> update(String reservationId, ReservationPatch patch) {
    final pending = _pendingUpdateByReservationId[reservationId];
    if (pending != null) return pending;
    final future = _updateNow(reservationId, patch);
    _pendingUpdateByReservationId[reservationId] = future;
    future
        .whenComplete(() => _pendingUpdateByReservationId.remove(reservationId))
        .ignore();
    return future;
  }

  Future<Reservation> _updateNow(
    String reservationId,
    ReservationPatch patch,
  ) async {
    final updated = await _store.updateReservation(reservationId, patch);
    notifyListeners();
    return updated;
  }

  /// Cancels for the rider. [fee] is the late-cancel fee the rider was
  /// shown and agreed to ([cancelTermsFor]); null when it was free.
  /// [shown]: those terms. The server takes the fee of the moment the
  /// cancel arrives, so the ride is read just before every try: a higher
  /// fee sends nothing and throws [ReservationCancelFeeRose], one the ride
  /// no longer says [ReservationCancelFeeUnknown]. A read without an answer
  /// does not hold the cancel back.
  Future<Reservation> cancel(
    String reservationId, {
    String? reason,
    Money? fee,
    ReservationCancelTerms? shown,
  }) {
    final pending = _pendingCancelByReservationId[reservationId];
    if (pending != null) return pending;
    final future = _cancelNow(
      reservationId,
      reason: reason,
      fee: fee,
      shown: shown,
    );
    _pendingCancelByReservationId[reservationId] = future;
    future
        .whenComplete(() => _pendingCancelByReservationId.remove(reservationId))
        .ignore();
    return future;
  }

  Future<Reservation> _cancelNow(
    String reservationId, {
    String? reason,
    Money? fee,
    ReservationCancelTerms? shown,
  }) async {
    Future<Reservation> send() =>
        _store.cancelReservation(reservationId, reason: reason, fee: fee);
    Reservation updated;
    if (shown == null || !serverBacked) {
      updated = await send();
    } else {
      // The ride can change while the cancel is on its way, and with it the
      // fee: read again and sent once more.
      for (var again = false; ; again = true) {
        await _checkCancelFee(reservationId, shown);
        try {
          updated = await send();
          break;
        } on ApiError catch (error) {
          if (error.isCancelFeeChanged) _askWithFeeOf(error, reservationId);
          if (again || !error.isVersionMismatch) rethrow;
        }
      }
    }
    notifyListeners();
    return updated;
  }

  /// The server refused the cancel for its fee. Only the fee is taken from
  /// the [refusal]: its projection is not the whole ride.
  Never _askWithFeeOf(ApiError refusal, String reservationId) {
    final ride = byId(reservationId);
    final fee = CancelPreview.fromWire(
      refusal.projection?['cancelPreview'],
    )?.onDevice(ServerClock.toDevice);
    if (ride == null || fee == null) throw const ReservationCancelFeeUnknown();
    throw ReservationCancelFeeRose(
      ReservationCancelTerms.said(fee, ride, _clock(), byRefusal: true),
    );
  }

  Future<void> _checkCancelFee(
    String reservationId,
    ReservationCancelTerms shown,
  ) async {
    final Reservation? ride;
    try {
      ride = await _store
          .getReservation(reservationId)
          .timeout(cancelFeeReadLimit);
    } catch (error) {
      AppLog.warning(
        'reservation.cancel.fee_read_failed',
        extra: {'error': error.toString()},
      );
      return;
    }
    if (ride == null || !ride.status.canCancel) return;
    final now = cancelTermsFor(ride);
    if (now.known
        ? !now.mustAskAgainAfter(shown)
        : !shown.known || shown.byRefusal) {
      return;
    }
    notifyListeners();
    if (!now.known) throw const ReservationCancelFeeUnknown();
    throw ReservationCancelFeeRose(now);
  }

  /// The assigned driver drops a scheduled ride before pickup.
  ///
  /// Distinct from [cancel], which is the rider ending their own reservation.
  /// Here the reservation stands — its time, route and price are unchanged —
  /// and it returns to waiting for a driver rather than being cancelled.
  Future<Reservation> driverCancelled(String reservationId) async {
    final current = await _store.getReservation(reservationId);
    if (current == null) {
      throw StateError('No reservation $reservationId to reassign.');
    }
    if (!current.status.isUpcoming || !current.status.hasDriver) {
      // Nothing assigned to drop, or the ride is already over.
      return current;
    }
    final updated = await _store.assignDriver(reservationId, driver: null);
    notifyListeners();
    return updated;
  }

  /// Applies an authoritative driver assignment from backend/realtime.
  ///
  /// This is intentionally separate from [assignMockDriver]: production
  /// transports may call this method, while local/demo code remains gated by
  /// the app environment.
  Future<Reservation> applyDriverAssignment(
    String reservationId, {
    required ReservationDriver driver,
  }) async {
    final updated = await _store.assignDriver(reservationId, driver: driver);
    notifyListeners();
    return updated;
  }

  /// Applies an authoritative driver cancellation from backend/realtime.
  Future<Reservation> applyDriverCancellation(String reservationId) {
    return driverCancelled(reservationId);
  }

  Future<Reservation> assignMockDriver(
    String reservationId, {
    ReservationDriver? driver,
  }) async {
    if (!_environment.allowsMockTransport) {
      throw StateError(
        'Mock driver assignment is forbidden for ${_environment.flavor.name}.',
      );
    }
    final updated = await _store.assignDriver(reservationId, driver: driver);
    notifyListeners();
    return updated;
  }

  /// How long after the scheduled pickup time a reservation may sit without
  /// a driver before the client stops showing "searching" and tells the rider
  /// honestly that no driver was found.
  ///
  /// Client-side mitigation only (Batch 9 Phase 106 / U4): reservations are
  /// local-only today and nothing assigns a driver, so without this a due
  /// ride stays in [ReservationStatus.driverAssignmentPending] forever. The
  /// real fix is server-driven dispatch with explicit no_driver_found /
  /// expired states.
  ///
  /// v0.18.39 §63 (P17, owner "15 min after pickup past"): the server now ends
  /// such a booked ride itself at pickup + noDriverStopAfterMin (default 15,
  /// contract.json#noDriverNearby.defaults), with no fee; the app says "No
  /// driver found" at the same time, not earlier.
  static const noDriverFoundAfter = Duration(minutes: 15);

  /// Reason recorded when the rider resolves a reservation that timed out
  /// without a driver.
  static const noDriverFoundReason = 'no_driver_found';

  /// Whether [ride] has passed its pickup time by [noDriverFoundAfter] and
  /// still has no driver assigned.
  bool isNoDriverFound(Reservation ride, {DateTime? now}) {
    final status = ride.status;
    if (status != ReservationStatus.scheduled &&
        status != ReservationStatus.driverAssignmentPending) {
      return false;
    }
    if (ride.driver != null) return false;
    final currentTime = now ?? _clock();
    return !currentTime.isBefore(
      ride.scheduledPickupAt.add(noDriverFoundAfter),
    );
  }

  /// v0.18.39 §63 (screenshot review rider-510): the pickup time passed, no
  /// driver yet, and the server has not ended it (pickup + 15 min): the page
  /// says "Still looking for a driver", never "Reservation confirmed".
  bool isStillLookingPastPickup(Reservation ride, {DateTime? now}) {
    final status = ride.status;
    if (status != ReservationStatus.scheduled &&
        status != ReservationStatus.driverAssignmentPending) {
      return false;
    }
    if (ride.driver != null) return false;
    final currentTime = now ?? _clock();
    return !currentTime.isBefore(ride.scheduledPickupAt) &&
        !isNoDriverFound(ride, now: currentTime);
  }

  /// Upcoming reservations currently in the "No driver found" state.
  List<Reservation> noDriverFound({DateTime? now}) =>
      upcoming().where((ride) => isNoDriverFound(ride, now: now)).toList();

  /// Cancels a reservation that timed out without a driver, recording why.
  Future<Reservation> resolveNoDriverFound(String reservationId) {
    return cancel(reservationId, reason: noDriverFoundReason);
  }

  Future<void> startLiveIfDue({DateTime? now}) async {
    final currentTime = now ?? _clock();
    final dispatch = _dispatch;
    var changed = false;
    for (final listed in upcoming()) {
      var ride = listed;
      final untilPickup = ride.scheduledPickupAt.difference(currentTime);

      if (dispatch != null) {
        if (ride.revealsDriver) {
          // Already on the road (possibly restored after a restart): make
          // sure the simulated trip is running. Idempotent.
          _driveMockTrip(dispatch, ride);
          continue;
        }
        final acceptAfter = dispatch.acceptAfterBooking;
        final acceptsNow =
            untilPickup <= dispatch.assignmentLead ||
            (acceptAfter != null &&
                !currentTime.isBefore(ride.createdAt.add(acceptAfter)));
        if (acceptsNow &&
            ride.driver == null &&
            (ride.status == ReservationStatus.scheduled ||
                ride.status == ReservationStatus.driverAssignmentPending) &&
            // Never resurrect a ride the rider has already been told has
            // no driver.
            !isNoDriverFound(ride, now: currentTime)) {
          final driver = dispatch.driverFor(ride);
          if (driver != null) {
            ride = await assignMockDriver(ride.reservationId, driver: driver);
            changed = true;
          }
        } else if (ride.status == ReservationStatus.driverAssigned &&
            ride.driver != null &&
            untilPickup > dispatch.assignmentLead) {
          // Simulated driver change: the repository keeps the driver who
          // handed the ride over, and the rider sees the new one.
          final next = dispatch.handoverFor(ride, currentTime);
          if (next != null) {
            ride = await assignMockDriver(ride.reservationId, driver: next);
            changed = true;
          }
        }
      }

      if (untilPickup > const Duration(minutes: 2)) continue;

      if (ride.status == ReservationStatus.scheduled) {
        // Starting assignment is a lifecycle transition; a missing payload
        // stays pending and never invents driver identity.
        await _store.assignDriver(ride.reservationId);
        changed = true;
        continue;
      }

      if (ride.status == ReservationStatus.driverAssigned &&
          ride.driver != null &&
          // SUP3-R2: on a server build the server owns the lifecycle (it
          // says when the driver is on the way). A status-only patch through
          // the server repository is a reschedule (quote + /reschedule),
          // refused this close to pickup (booking_too_soon), every tick.
          _store is! ServerBackedRepository) {
        // Preserve the established contract: a real assigned driver becomes
        // en-route when the pickup window opens. The clock changes status
        // only; it never creates identity, movement or cancellation.
        final enRoute = await _store.updateReservation(
          ride.reservationId,
          const ReservationPatch(status: ReservationStatus.driverEnRoute),
        );
        changed = true;
        if (dispatch != null) _driveMockTrip(dispatch, enRoute);
      }
    }
    if (changed) notifyListeners();
  }

  void _driveMockTrip(ReservationDispatch dispatch, Reservation ride) {
    final id = ride.reservationId;
    dispatch.driveTrip(id, ride.status, (from, to) async {
      final current = byId(id);
      // The rider cancelled, the driver dropped, or anything else moved the
      // ride on: the simulation stops rather than overwrite it.
      if (current == null || current.status != from || current.driver == null) {
        return false;
      }
      await update(id, ReservationPatch(status: to));
      return true;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _trailingTimer?.cancel();
    _trailingTimer = null;
    _trailing?.complete();
    _trailing = null;
    _mockDispatch?.dispose();
    super.dispose();
  }

  Future<Reservation> planReturn(
    Reservation origin, {
    required DateTime scheduledPickupAt,
    DateTime? estimatedDropoffAt,
    ReservationPlace? pickup,
    ReservationPlace? destination,
    String? paymentMethod,
    double? price,
    String? categoryId,
    String? categoryName,
    String? categoryImage,
    int? passengerCount,
    String? note,
  }) {
    return create(
      ReservationDraft(
        scheduledPickupAt: scheduledPickupAt,
        estimatedDropoffAt: estimatedDropoffAt,
        pickup: pickup ?? origin.destination,
        destination: destination ?? origin.pickup,
        categoryId: categoryId ?? origin.categoryId,
        categoryName: categoryName ?? origin.categoryName,
        categoryImage: categoryImage ?? origin.categoryImage,
        passengerCount: passengerCount ?? origin.passengerCount,
        price: price ?? origin.price,
        currency: origin.currency,
        paymentMethod: paymentMethod ?? origin.paymentMethod,
        paymentBrand: paymentMethod == null ? origin.paymentBrand : null,
        note: note ?? origin.note,
        parentReservationId: origin.reservationId,
      ),
    );
  }
}
