import 'dart:async';

import 'package:movera_rider/core/auth/token_store.dart';

import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/router/ride_stage_observer.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/web/web_search_interrupted.dart';
import 'package:movera_rider/core/debug/web_qa_hooks.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/auth/application/pending_rider_name.dart';
import 'package:movera_rider/features/auth/presentation/rider_name.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/history/data/on_demand_ride_history_store.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/application/search_interrupted_notice.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/data/trip_price.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/data/last_completed_ride.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';

enum RestoredSurface { home, finding, waiting, complete }

class RideRestoreCoordinator {
  RideRestoreCoordinator({
    RideSnapshotStoreReader? reader,
    bool Function()? skipRestore,
    RideRealtimeResync? resync,
    bool Function()? authRequired,
    bool Function()? authPreview,
    Future<bool> Function()? hasSession,
    bool Function()? sessionUnreadable,
    SearchInterruptedNotice? interruptedNotice,
    Future<PendingCancel?> Function(String rideId)? pendingCancel,
    Future<PendingCancelResult?> Function(String rideId)? flushCancel,
    Future<RideSnapshot?> Function()? serverActiveTrip,
  }) : _reader = reader ?? RideSnapshotStore.read,
       _flushCancel = flushCancel ?? _defaultFlushCancel,
       _serverActiveTrip = serverActiveTrip ?? _defaultServerActiveTrip,
       _pendingCancel = pendingCancel ?? PendingCancelStore.find,
       _skipRestore = skipRestore ?? defaultSkipRestore,
       _resync = resync ?? _defaultResync,
       _authRequired = authRequired ?? _defaultAuthRequired,
       _authPreview = authPreview ?? _defaultAuthPreview,
       _hasSession = hasSession ?? _defaultHasSession,
       _sessionUnreadable = sessionUnreadable ?? _defaultSessionUnreadable,
       _interruptedNotice = interruptedNotice ?? SearchInterruptedNotice();

  final Future<RideSnapshot?> Function() _reader;
  final bool Function() _skipRestore;
  final RideRealtimeResync _resync;
  final bool Function() _authRequired;
  final bool Function() _authPreview;
  final Future<bool> Function() _hasSession;
  final bool Function() _sessionUnreadable;

  static bool _defaultSessionUnreadable() =>
      tokensUnreadable(AppScope.instance.tokens);

  /// RIDER-KEYCHAIN: Sign in is the root only because the session could not
  /// be read (iOS, locked before the first unlock, e.g. a push woke the
  /// app). On the next return to the front the gate looks again and, when
  /// the session reads, opens the app as a cold start would.
  bool get signInWhileUnreadable => _signInWhileUnreadable && authRootShowing;
  set signInWhileUnreadable(bool value) => _signInWhileUnreadable = value;

  /// Only while Sign in is the root: a rider who signs in by hand on it
  /// leaves Sign in, which ends it (Fable on #799, point 3).
  bool _signInWhileUnreadable = false;

  /// The no-session Sign in root, noting when it is only an unreadable
  /// Keychain.
  Widget _noSessionRoot() {
    if (_sessionUnreadable()) {
      signInWhileUnreadable = true;
      return _signInRoot('keychain_unreadable');
    }
    signInWhileUnreadable = false;
    return _signInRoot('no_session');
  }

  /// RIDER-KEYCHAIN: after a Sign in root caused by an unreadable session,
  /// the session is read again; when it reads, the app opens as a cold start
  /// (ride restore included). True when it re-entered.
  Future<bool> _reenterIfSessionReadable() async {
    if (!signInWhileUnreadable || !authRootShowing) return false;
    if (!await _hasSession()) return false;
    signInWhileUnreadable = false;
    AppLog.info('auth.root', extra: {'cause': 'keychain_readable_again'});
    final page = await root();
    onReplaceRoot?.call(page);
    return true;
  }

  final SearchInterruptedNotice _interruptedNotice;
  final Future<PendingCancel?> Function(String rideId) _pendingCancel;
  final Future<PendingCancelResult?> Function(String rideId) _flushCancel;
  final Future<RideSnapshot?> Function() _serverActiveTrip;

  /// Tests only: the server's active trip of [openRideGoing].
  @visibleForTesting
  Future<RideSnapshot?> Function()? debugServerActiveTrip;

  /// How long a cold restore waits for the server's answer to a queued
  /// cancel before it shows the ride as still cancelling.
  static const queuedCancelWait = Duration(seconds: 4);

  /// rider-u174: how long a cold start with no ride on this device waits
  /// for the server's active trip before it shows Home. A hanging network
  /// used to hold a blank screen for the client's full timeout (about
  /// 30 s); a trip that comes back later still opens.
  static const serverTripWait = Duration(seconds: 2);

  static Future<PendingCancelResult?> _defaultFlushCancel(String rideId) =>
      FindingDriverController.flushPendingCancels()
          .then<PendingCancelResult?>((results) => results[rideId])
          .timeout(queuedCancelWait, onTimeout: () => null);

  static Future<RideSnapshot?> _defaultServerActiveTrip() =>
      AppScope.instance.activeTrips.fetchActive();

  /// ARCH-12: when this device holds no live ride, asks the server for the
  /// rider's active trip (contract C-5) and, if there is one, saves it as
  /// the snapshot so restore and push taps can open it. [expectedRideId]
  /// limits it to that ride. Never replaces a live ride (a search or a trip)
  /// this device has, and returns null on any failure: restore then behaves
  /// as before.
  Future<RideSnapshot?> adoptServerActiveTrip({String? expectedRideId}) async {
    lastActiveTripReadFailure = null;
    try {
      // Owner 2026-11-07 (S5): only a live ride stored here wins. A leftover
      // receipt or a non-ride snapshot of another trip kept the booked trip
      // the server reports off screen.
      if (_holdsLiveRide(await _reader())) return null;
      final trip = await _serverActiveTrip();
      final id = trip?.rideId?.trim();
      if (trip == null || id == null || id.isEmpty || trip.status.isTerminal) {
        return null;
      }
      if (expectedRideId != null && id != expectedRideId.trim()) return null;
      // Owner 2026-11-07 "retours en arrière": a finished trip (completed,
      // payment, rating pending) is never brought back on its own: after
      // Done a late server answer reopened the receipt. Only a tap on that
      // ride's own notification opens it, and not the ride just closed here.
      if (trip.status.isCompletedSurface) {
        final session = AppScope.instance.ride;
        if (expectedRideId == null ||
            (session.suppressRestore && session.rideId?.trim() == id)) {
          return null;
        }
      }
      // The rider's cancel of this trip is still on its way: it is not
      // brought back.
      if (await _pendingCancel(id) != null) return null;
      // The lookup may have been slow: a ride this device started meanwhile
      // keeps its own snapshot.
      final leftover = await _reader();
      if (_holdsLiveRide(leftover)) return null;
      // #521 "no jump back": a late / stale server answer for the ride whose
      // receipt or rating is stored here (or that just closed here) never
      // reopens its trip.
      if (leftover?.rideId?.trim() == id) {
        final session = AppScope.instance.ride;
        if (surfaceFor(leftover) == RestoredSurface.complete ||
            (session.suppressRestore && session.rideId?.trim() == id)) {
          return null;
        }
      }
      await _setAsideLeftover(leftover, id);
      // Before boarding the waiting has its own counter (owner Q5): the last
      // price this phone showed of the ride stays, however old it is.
      final seen =
          trip.fareHoldsWaiting && TripPrice.beforeBoarding(trip.status)
          ? await RideSnapshotStore.readForArchive()
          : null;
      await RideSnapshotStore.save(
        seen != null && seen.rideId?.trim() == id
            ? trip.copyWith(
                price: seen.price,
                moveraDiscountMinor: seen.moveraDiscountMinor,
              )
            : trip,
      );
      AppLog.info(
        'ride.restore.server_active_trip',
        extra: {'rideId': id, 'status': trip.status.name},
      );
      return await _reader() ?? trip;
    } catch (error) {
      lastActiveTripReadFailure = error;
      AppLog.warning('restore.active_trip_failed', extra: {'error': '$error'});
      return null;
    }
  }

  /// R4 (contract v0.18.83 `bookedRideSeen.pollBackoff`): why the last
  /// [adoptServerActiveTrip] failed (busy, time-out, no network), or null
  /// when it was answered. Home's poll (RiderTripWatch) backs off on it.
  Object? lastActiveTripReadFailure;

  /// Before the server's trip [tripId] takes the snapshot slot: a finished
  /// ride of another trip left here (its receipt / rating) is kept in History
  /// when History has no record of it yet, then the slot is cleared.
  Future<void> _setAsideLeftover(RideSnapshot? leftover, String tripId) async {
    final oldId = leftover?.rideId?.trim();
    if (leftover == null || oldId == null || oldId.isEmpty || oldId == tripId) {
      return;
    }
    if (surfaceFor(leftover) == RestoredSurface.complete) {
      try {
        final history = await OnDemandRideHistoryStore.read();
        if (!history.any((r) => r.reservationId == 'ondemand-$oldId')) {
          await OnDemandRideHistoryStore.archive(
            leftover,
            terminalStatus: leftover.status,
            endedAt: leftover.completedAt,
          );
        }
      } catch (error) {
        AppLog.warning(
          'ride.restore.leftover_archive_failed',
          extra: {'rideId': oldId, 'error': '$error'},
        );
      }
    }
    AppLog.info(
      'ride.restore.leftover_replaced',
      extra: {'rideId': oldId, 'status': leftover.status.name, 'by': tripId},
    );
    await RideSnapshotStore.clear();
  }

  /// A stored ride this device still shows: a search or a trip.
  bool _holdsLiveRide(RideSnapshot? snapshot) {
    final surface = surfaceFor(snapshot);
    return surface == RestoredSurface.finding ||
        surface == RestoredSurface.waiting;
  }

  /// Opens the rider's live trip from the server in place of Home, also
  /// when Where to or Select ride is on top: a rider with a ride going sees
  /// it and cannot book a second one (owner, live test 2026-10-26). Never
  /// over Sign in, and not when a ride already shows.
  Widget? _showLiveRide(RideSnapshot trip) {
    if (authRootShowing || !_holdsLiveRide(trip)) return null;
    // A pushed Finding / Waiting / trip / receipt is on screen while
    // [showing] is still `home`: it is never popped and rebuilt.
    if (rideStageOnScreen()) return null;
    if (showing == RestoredSurface.finding ||
        showing == RestoredSurface.waiting) {
      return null;
    }
    if (!atRoot) {
      try {
        moveraNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      } catch (error) {
        AppLog.warning('ride.restore.pop_failed', extra: {'error': '$error'});
      }
    }
    final page = pageFor(trip);
    onReplaceRoot?.call(page);
    return page;
  }

  /// NAV-15: completes once the first [root] call has resolved, so a
  /// notification opener on a cold start does not race the gate's own
  /// restore. Already complete when no [root] call ever started (hosts
  /// without a gate).
  Completer<void>? _firstRoot;
  Future<void> get firstRootResolved =>
      _firstRoot?.future ?? Future<void>.value();

  /// Tests: the next [root] is a new app start.
  @visibleForTesting
  void debugNewStart() => _firstRoot = null;

  /// PR-3 follow-up: a reload while the rider's cancel was still on its way
  /// leaves the snapshot behind with the cancel queued in the outbox.
  ///
  /// RC-03: the queued cancel is sent first and only the server's answer
  /// ends the ride here. Confirmed (or the ride is gone): archive it, drop
  /// the snapshot and restore Home. Refused (a driver accepted first) or no
  /// answer yet (offline): the ride is restored, and a restored search shows
  /// the cancel as still on its way until the server answers.
  Future<RideSnapshot?> _dropIfCancelQueued(RideSnapshot? snapshot) async {
    final id = snapshot?.rideId?.trim();
    if (snapshot == null || id == null || id.isEmpty) return snapshot;
    // A mounted search that owns this ride is waiting for the server's
    // answer itself (a 409 must still be able to move it to Waiting).
    if (FindingDriverController.active?.ownedRideId == id) return snapshot;
    PendingCancel? queued;
    try {
      queued = await _pendingCancel(id);
    } catch (_) {
      return snapshot;
    }
    if (queued == null) return snapshot;
    PendingCancelResult? answer;
    try {
      answer = await _flushCancel(id);
    } catch (error) {
      AppLog.warning(
        'ride.restore.cancel_flush_failed',
        extra: {'rideId': id, 'error': '$error'},
      );
    }
    AppLog.info(
      'ride.restore.cancel_queued',
      extra: {'rideId': id, 'answer': answer?.name ?? 'none'},
    );
    // An end-early that went through ends the trip, it does not cancel it:
    // the restored trip resyncs and shows how the server closed it. So does
    // a trip the server had already closed some other way (rider-r4-24:
    // `ended`, e.g. no driver found), which is not the rider's cancel.
    if (queued.command != PendingCancelCommand.cancel ||
        (answer != PendingCancelResult.sent &&
            answer != PendingCancelResult.gone)) {
      return snapshot;
    }
    final session = AppScope.instance.ride;
    if (session.rideId == null || session.rideId == id) {
      session.backendReconcile(RideStatus.cancelledByRider, id: id);
    }
    try {
      await OnDemandRideHistoryStore.archiveCancelledThenClear(
        snapshot: snapshot,
        reasonId: queued.reasonId,
      );
    } catch (_) {
      await RideSnapshotStore.clear();
    }
    // The rider's own cancel went through: nothing was interrupted
    // (rider-u117).
    clearSearchLive();
    return null;
  }

  static Future<void> _defaultResync(String rideId) =>
      AppScope.instance.rideRealtime.reconnectAndResync(rideId);

  static bool _defaultAuthRequired() => AppEnv.current.authRequired;

  static bool _defaultAuthPreview() => AppEnv.current.authPreview;

  static Future<bool> _defaultHasSession() async {
    final access = await AppScope.instance.tokens.readAccess();
    final refresh = await AppScope.instance.tokens.readRefresh();
    return access?.isNotEmpty == true && refresh?.isNotEmpty == true;
  }

  Future<bool> _shouldRequireSignIn(RideSnapshot? snapshot) async {
    if (!_authRequired()) return false;
    if (await _hasSession()) return false;
    // The snapshot is kept. A missing session is often not a sign-out: web
    // reloads lose tokens that only lived in memory, and an expired refresh
    // ends the session mid-ride. Sign-in is still required first, and
    // [resumeIfNeeded] refuses to restore while signed out; after sign-in the
    // ride is re-read from the server, which owns it. Wiping a previous
    // rider's data on sign-out / account switch belongs to the sign-out flow.
    return true;
  }

  /// The demo's sign-in preview (installed PWA, `?auth_preview=1`) is for a
  /// tester who has not signed in yet. A signed-in rider whose tab reloads
  /// (iOS Safari drops PWA tabs under memory pressure) keeps the session and
  /// restores normally.
  Future<bool> _showsAuthPreview(RideSnapshot? snapshot) async {
    if (snapshot != null || !_authPreview()) return false;
    if (await _hasSession()) {
      AppLog.info('auth.root', extra: {'cause': 'preview_session_kept'});
      return false;
    }
    return true;
  }

  /// No PII: only why the root is Sign in, so a reload that lost the
  /// session can be told apart from a real sign-out.
  static Widget _signInRoot(String cause) {
    AppLog.info('auth.root', extra: {'cause': cause, 'surface': 'signIn'});
    return const SignIn();
  }

  Widget _gatedHome() {
    if (!_authRequired()) return const Home();
    return _AuthenticatedHomeGate(
      hasSession: _hasSession,
      sessionUnreadable: _sessionUnreadable,
    );
  }

  RestoredSurface showing = RestoredSurface.home;
  int restores = 0;
  void Function(Widget page)? onReplaceRoot;

  /// True while the root gate shows Sign in or the new-rider name step.
  /// Ride surfaces, notifications and Safety must not open over it.
  bool authRootShowing = false;

  /// Reads the interrupted-search notice and clears it, so the rider is told
  /// once.
  bool takeSearchInterrupted() => _interruptedNotice.take();

  /// Record that a live ride was dropped rather than resumed.
  void noteSearchInterrupted() => _interruptedNotice.note();

  void _noteDropped(RestoredSurface surface) {
    if (surface == RestoredSurface.finding ||
        surface == RestoredSurface.waiting) {
      noteSearchInterrupted();
    }
  }

  /// Tests: pretend Profile/Wallet is open so resume must not navigate.
  bool Function()? debugAtRoot;

  /// True while a pushed ride screen (Finding, Waiting, the trip, the
  /// receipt) is in the navigator: Home is not really on screen then.
  static bool Function() rideStageOnScreen = () =>
      RideStageRouteObserver.rideOnScreen;

  static final instance = RideRestoreCoordinator(
    interruptedNotice: SearchInterruptedNotice.shared,
  );

  /// A live ride in this browser must survive reload, crash, PWA eviction
  /// and Safari tab recovery. localStorage is per-browser, so a stranger
  /// tapping the public link never sees someone else's trip.
  static bool defaultSkipRestore() => false;

  void goHome({bool replaceRoot = true}) {
    // Deliberately back to Home: nothing to explain on the next load.
    clearSearchLive();
    showing = RestoredSurface.home;
    reportRestoreSurface(RestoredSurface.home.name);
    unawaited(() async {
      try {
        await RideSnapshotStore.clear();
      } catch (error) {
        AppLog.warning(
          'restore.snapshot_clear_failed',
          extra: {'error': '$error'},
        );
      }
    }());
    // Normal pushed ride flows already reveal the existing Home when the
    // navigator pops to root. Rebuilding the root Home again causes a visible
    // double transition and unnecessary map/controller churn. Cold-restored
    // ride surfaces still need an explicit root replacement.
    if (replaceRoot) onReplaceRoot?.call(_gatedHome());
  }

  /// Swaps the root gate's child. Returns false when no gate is mounted (the
  /// gate clears [onReplaceRoot] when it is disposed), so callers can fall
  /// back to the navigator instead of believing an invisible swap happened.
  bool replaceRootSurface(Widget page, RestoredSurface surface) {
    final replace = onReplaceRoot;
    if (replace == null) return false;
    showing = surface;
    reportRestoreSurface(surface.name);
    replace(page);
    return true;
  }

  /// Chrome Refresh / bfcache leave fires pagehide. The live snapshot stays
  /// so a crash or reload can reopen the same trip.
  void onPageHide() {
    unawaited(() async {
      try {
        await RideSnapshotStore.touchCurrent();
      } catch (error) {
        AppLog.warning(
          'restore.snapshot_touch_failed',
          extra: {'error': '$error'},
        );
      }
    }());
  }

  RestoredSurface surfaceFor(RideSnapshot? snapshot) {
    if (snapshot == null || snapshot.status.isTerminal || !snapshot.isFresh) {
      return RestoredSurface.home;
    }
    switch (snapshot.status) {
      case RideStatus.findingDriver:
      case RideStatus.searchDelayed:
      case RideStatus.bookingRequested:
        return RestoredSurface.finding;
      case RideStatus.driverAssigned:
      case RideStatus.driverArriving:
      case RideStatus.driverWaiting:
      case RideStatus.tripStarted:
      case RideStatus.tripInProgress:
      case RideStatus.approachingDropoff:
        return RestoredSurface.waiting;
      default:
        if (snapshot.status.isCompletedSurface) {
          return RestoredSurface.complete;
        }
        return RestoredSurface.home;
    }
  }

  Widget pageFor(RideSnapshot? snapshot) {
    final surface = surfaceFor(snapshot);
    showing = surface;
    restores += 1;
    reportRestoreSurface(surface.name);
    if (snapshot == null || surface == RestoredSurface.home) {
      return const Home();
    }
    // Rebuilding the screen is not enough: the ride's identity lives in
    // AppScope, and a cold restore starts with it empty. Without this the
    // restored search has no rideId, so Cancel reaches no ride to cancel and
    // raising the offer refuses because it cannot name the ride it belongs to.
    // Phase 135: seed authoritativeVersion from the snapshot's own ordering
    // number so a subsequent lower-versioned event - like the findingDriver
    // reset a freshly-reconnected mock transport unconditionally emits - is
    // correctly rejected as stale instead of silently regressing this
    // restore. Without a persisted version there is nothing to protect
    // against; that gap is closed as soon as the first live event persists
    // one (see DriverTrackingController._persistLiveStatus).
    // ARCH-1: only server-issued ordering may seed the session. savedAt is
    // the device clock at the last local save; used as the server time it
    // made a driver assignment from just before the reload look stale.
    final session = AppScope.instance.ride;
    session.backendReconcile(
      snapshot.status,
      id: snapshot.rideId,
      version: snapshot.version,
      updatedAt: snapshot.serverUpdatedAt,
    );
    _adoptBookingIds(snapshot);
    final pickup = LatLng(snapshot.pickupLat, snapshot.pickupLng);
    final drop = LatLng(snapshot.destinationLat, snapshot.destinationLng);
    final realtime = AppScope.instance.rideRealtime;
    if (surface == RestoredSurface.complete &&
        AppEnv.demoBinary &&
        realtime is MockRideRealtime) {
      // rider-u173: the demo goes on from the stored post-trip stage; with
      // nothing primed it searched for and drove the finished trip again.
      realtime.primeResume(
        status: snapshot.status,
        driver: snapshot.driver,
        version: snapshot.version,
      );
    }
    if (surface == RestoredSurface.waiting) {
      // Phase 135: this is the other half of the fix. Only this call site
      // actually knows the restore is genuine (a normal live continuation
      // never goes through pageFor), so priming happens here rather than in
      // WaitingForDriver itself, which cannot tell a real restore apart from
      // a screen mounting fresh mid-session with an already-matched status.
      if (AppEnv.demoBinary &&
          realtime is MockRideRealtime &&
          snapshot.status.isMatched) {
        realtime.primeResume(
          status: snapshot.status,
          driver: snapshot.driver,
          version: snapshot.version,
          // rider-24: the driver approaches this trip's pickup.
          pickupLat: snapshot.pickupLat,
          pickupLng: snapshot.pickupLng,
        );
      }
    }
    switch (surface) {
      case RestoredSurface.finding:
        return FindingDrivers(
          pickupAddress: snapshot.pickupAddress,
          destinationAddress: snapshot.destinationAddress,
          pickupPosition: pickup,
          destinationPosition: drop,
          rideType: snapshot.rideType,
          price: snapshot.price,
          moveraDiscountMinor: snapshot.moveraDiscountMinor,
          currency: snapshot.currency,
          paymentMethod: snapshot.paymentMethod,
          paymentMethodId: snapshot.paymentMethodId,
          walletAmountMinor: snapshot.walletAmountMinor,
          notes: snapshot.notes,
          stops: snapshot.stops,
          searchStartedAt: snapshot.searchStart,
          createdAt: snapshot.createdAt,
          // v0.18.169: the kept line draws at once after a reopen.
          routePolyline: snapshot.routePolyline,
        );
      case RestoredSurface.waiting:
        // T20 (3): the one road to the ride page, as the live accept takes
        // it.
        return RidePageRoad.of(snapshot);
      case RestoredSurface.complete:
        // Cold restore rebuilds this in-memory completion context from the
        // still-owned snapshot so driver/vehicle/route/booked-price cards are
        // truthful after reload or process death.
        LastCompletedRide.remember(snapshot);
        return RideCompleted(status: snapshot.status, rideId: snapshot.rideId);
      case RestoredSurface.home:
        return const Home();
    }
  }

  void _adoptBookingIds(RideSnapshot snapshot) {
    final session = AppScope.instance.ride;
    if (session.rideId != snapshot.rideId) return;
    session.bookedCategoryId = snapshot.categoryId ?? session.bookedCategoryId;
    session.bookedPaymentMethodId =
        snapshot.paymentMethodId ?? session.bookedPaymentMethodId;
    session.bookedMaxOfferMinor =
        snapshot.maxOfferMinor ?? session.bookedMaxOfferMinor;
    session.bookedFareMinor =
        snapshot.bookedFareMinor ?? session.bookedFareMinor;
    session.bookedQuoteId = snapshot.quoteId ?? session.bookedQuoteId;
  }

  Future<Widget> root() async {
    final first = _firstRoot ??= Completer<void>();
    try {
      return await _root();
    } finally {
      // On the event queue, so the gate's own `.then` (which shows the page
      // and sets [authRootShowing]) has run before a waiting opener resumes.
      Timer.run(() {
        if (!first.isCompleted) first.complete();
      });
    }
  }

  Future<Widget> _root() async {
    reportRestoreSurface('hold');
    if (_skipRestore()) {
      RideSnapshot? snapshot;
      try {
        snapshot = await _reader();
        _noteDropped(surfaceFor(snapshot));
      } catch (error) {
        AppLog.warning(
          'restore.snapshot_read_failed',
          extra: {'error': '$error'},
        );
      }
      showing = RestoredSurface.home;
      reportRestoreSurface(RestoredSurface.home.name);
      unawaited(RideSnapshotStore.clear());
      if (await _shouldRequireSignIn(snapshot)) {
        return _noSessionRoot();
      }
      if (await _showsAuthPreview(snapshot)) {
        return _signInRoot('cold_boot_preview');
      }
      return await _nameStepOr(const Home());
    }
    try {
      final snapshot = await _dropIfCancelQueued(await _reader());
      AppLog.info(
        'ride.restore.cold',
        extra: {'status': snapshot?.status.name ?? 'none'},
      );
      if (await _shouldRequireSignIn(snapshot)) {
        showing = RestoredSurface.home;
        reportRestoreSurface('signIn');
        return _noSessionRoot();
      }
      if (await _showsAuthPreview(snapshot)) {
        reportRestoreSurface('signInPreview');
        return _signInRoot('cold_boot_preview');
      }
      if (snapshot == null) {
        final initialName = await PendingRiderName.read();
        if (initialName != null) {
          // rider-u74: signed in, but the new rider's name step never
          // finished (reload or kill on it).
          reportRestoreSurface('riderName');
          return RiderNameScreen(initialName: initialName);
        }
      }
      return pageFor(snapshot ?? await _serverTripForColdStart());
    } catch (error) {
      AppLog.error('ride.restore.corrupt', extra: {'reason': error.toString()});
      showing = RestoredSurface.home;
      reportRestoreSurface(RestoredSurface.home.name);
      if ((_authRequired() || _authPreview()) && !await _hasSession()) {
        return _signInRoot('restore_failed');
      }
      return const Home();
    }
  }

  /// [fallback], unless a new rider still owes their name (rider-u74).
  Future<Widget> _nameStepOr(Widget fallback) async {
    final initialName = await PendingRiderName.read();
    return initialName == null
        ? fallback
        : RiderNameScreen(initialName: initialName);
  }

  /// The server's active trip when it answers within [serverTripWait];
  /// otherwise null (Home shows), and a trip that arrives later replaces
  /// the root while the rider is still on Home.
  Future<RideSnapshot?> _serverTripForColdStart() {
    final lookup = adoptServerActiveTrip();
    return lookup.timeout(
      serverTripWait,
      onTimeout: () {
        AppLog.info('ride.restore.server_active_trip_slow');
        unawaited(lookup.then(_openLateServerTrip));
        return null;
      },
    );
  }

  void _openLateServerTrip(RideSnapshot? trip) {
    if (trip == null || showing != RestoredSurface.home) return;
    _showLiveRide(trip);
  }

  bool get atRoot {
    final override = debugAtRoot;
    if (override != null) return override();
    try {
      final nav = moveraNavigatorKey.currentState;
      if (nav == null) return true;
      return !nav.canPop();
    } catch (_) {
      return true;
    }
  }

  /// Immediately gives a newly created on-demand ride a visible owner when
  /// the Select Ride surface disappears before it can push Finding.
  ///
  /// This is a post-create recovery path, not normal resume. The backend ride
  /// already exists, so silently waiting for a later app lifecycle event would
  /// leave a live orphan ride.
  Future<bool> recoverCreatedFinding(
    String rideId, {
    RideRealtime? realtime,
  }) async {
    final expectedId = rideId.trim();
    if (expectedId.isEmpty) return false;

    final snapshot = await _reader();
    if (snapshot == null ||
        snapshot.rideId?.trim() != expectedId ||
        snapshot.status.isTerminal ||
        !snapshot.isFresh) {
      return false;
    }

    AppScope.instance.ride.backendReconcile(
      snapshot.status,
      id: expectedId,
      version: snapshot.version,
      updatedAt: snapshot.serverUpdatedAt,
    );
    _adoptBookingIds(snapshot);

    // A driver can have taken it already: then its ride page.
    final surface = surfaceFor(snapshot);
    if (surface == RestoredSurface.waiting) {
      return _putOnScreen(() => _pageOf(snapshot), surface);
    }
    final finding = FindingDrivers(
      pickupAddress: snapshot.pickupAddress,
      destinationAddress: snapshot.destinationAddress,
      pickupPosition: LatLng(snapshot.pickupLat, snapshot.pickupLng),
      destinationPosition: LatLng(
        snapshot.destinationLat,
        snapshot.destinationLng,
      ),
      rideType: snapshot.rideType,
      price: snapshot.price,
      moveraDiscountMinor: snapshot.moveraDiscountMinor,
      currency: snapshot.currency,
      paymentMethod: snapshot.paymentMethod,
      paymentMethodId: snapshot.paymentMethodId,
      walletAmountMinor: snapshot.walletAmountMinor,
      notes: snapshot.notes,
      stops: snapshot.stops,
      searchStartedAt: snapshot.searchStart,
      createdAt: snapshot.createdAt,
      routePolyline: snapshot.routePolyline,
      realtime: realtime,
    );

    return _putOnScreen(() async {
      await RideSnapshotStore.save(snapshot);
      return finding;
    }, RestoredSurface.finding);
  }

  /// The page of [trip], saved first: the page it replaces has closed by then
  /// and can no longer save its own ride over it.
  Future<Widget> _pageOf(RideSnapshot trip) async {
    await RideSnapshotStore.save(trip);
    return pageFor(trip);
  }

  /// Puts a ride's [page] on screen in place of everything there.
  Future<bool> _putOnScreen(
    Future<Widget> Function() page,
    RestoredSurface surface,
  ) async {
    final nav = moveraNavigatorKey.currentState;
    final replace = onReplaceRoot;
    if (replace != null) {
      // Default app topology: remove the platform map of Home or of another
      // ride's page for one full frame before this page's map mounts.
      showing = surface;
      reportRestoreSurface(
        surface == RestoredSurface.finding
            ? 'recoveringFinding'
            : 'recoveringRide',
      );
      replace(const _RideRecoveryBarrier());
      if (nav != null && nav.canPop()) {
        nav.popUntil((route) => route.isFirst);
      }
      await WidgetsBinding.instance.endOfFrame;
      replace(await page());
      reportRestoreSurface(surface.name);
      return true;
    }

    // Isolated hosts/tests may not mount RideRestoreGate. The navigator is
    // still a valid immediate recovery owner in that topology.
    if (nav == null) return false;
    showing = surface;
    reportRestoreSurface(surface.name);
    final opened = await page();
    unawaited(
      nav.push<void>(
        RideStageTransition(
          opened,
          settings: RouteSettings(
            name: surface == RestoredSurface.finding
                ? AppRoutes.findingDriver
                : AppRoutes.waitingForDriver,
          ),
        ),
      ),
    );
    return true;
  }

  /// Opens [rideId] when the server says that it is the rider's ride going,
  /// also in place of another ride's page. False: the server does not say so.
  /// [told]: the rider reads that it is the ride already going.
  Future<bool> openRideGoing({
    String? rideId,
    bool told = false,
    ActiveTripRepository? activeTrips,
  }) async {
    final RideSnapshot? trip;
    try {
      trip =
          await (activeTrips?.fetchActive ??
              debugServerActiveTrip ??
              _serverActiveTrip)();
    } catch (error) {
      AppLog.warning('restore.active_trip_failed', extra: {'error': '$error'});
      return false;
    }
    final id = trip?.rideId?.trim();
    if (trip == null || id == null || id.isEmpty || !_holdsLiveRide(trip)) {
      return false;
    }
    if (rideId != null && id != rideId.trim()) return false;
    // #521 "no jump back": a late answer about the ride closed here.
    final session = AppScope.instance.ride;
    if (session.suppressRestore && session.rideId?.trim() == id) return false;
    final shown =
        FindingDriverController.active?.ownedRideId == id ||
        (showing == RestoredSurface.waiting && session.rideId?.trim() == id);
    if (!shown) {
      final going = trip;
      final opened = await _putOnScreen(() async {
        await _setAsideLeftover(await _reader(), id);
        return _pageOf(going);
      }, surfaceFor(trip));
      if (!opened) return false;
    }
    if (told) await sayRideGoing();
    return true;
  }

  /// "You already have a ride going. Here it is.", on the page on screen.
  Future<void> sayRideGoing() async {
    await WidgetsBinding.instance.endOfFrame;
    final context = moveraNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(context.l10n.rideAlreadyGoingOpened)),
    );
  }

  /// The resume in flight, if any.
  Future<Widget?>? _resuming;

  /// Owner 2026-11-07 ("Yes, build it"): the lifecycle resume and the
  /// RiderTripWatch check fired at the same moment; the second run, holding
  /// its old empty snapshot, put Home over the booked ride the first had
  /// just opened. One resume at a time: a call made while one runs joins it.
  Future<Widget?> resumeIfNeeded() =>
      _resuming ??= _resumeIfNeeded().whenComplete(() => _resuming = null);

  Future<Widget?> _resumeIfNeeded() async {
    if (_skipRestore()) {
      unawaited(RideSnapshotStore.clear());
      if (showing == RestoredSurface.finding ||
          showing == RestoredSurface.waiting) {
        _noteDropped(showing);
        goHome();
      } else {
        showing = RestoredSurface.home;
      }
      return null;
    }
    // RIDER-KEYCHAIN: Sign in shown only because the session was unreadable
    // looks again now.
    if (await _reenterIfSessionReadable()) return null;
    // Never draw a ride over Sign in: the rider has to sign in first, and
    // enterMoveraApp resumes the kept ride afterwards.
    if (authRootShowing) return null;
    if (_authRequired() && !await _hasSession()) return null;
    var snapshot = await _reader();
    final id = snapshot?.rideId;
    if (id != null) {
      try {
        await _resync(id);
      } catch (error) {
        AppLog.warning('restore.resync_failed', extra: {'error': '$error'});
      }
      try {
        snapshot = await _reader();
      } catch (error) {
        AppLog.warning(
          'restore.snapshot_read_failed',
          extra: {'error': '$error'},
        );
      }
    }
    snapshot = await _dropIfCancelQueued(snapshot);
    // Back in the app with no live ride stored here: the server may hold
    // one (booked before a reload, on another device, or a snapshot that
    // went stale). It is shown instead of Home.
    if (!_holdsLiveRide(snapshot) &&
        showing == RestoredSurface.home &&
        !rideStageOnScreen()) {
      final live = await adoptServerActiveTrip();
      if (live != null) return _showLiveRide(live);
    }
    if (!atRoot) return null;
    // The lookups above may have taken a while: a ride saved meanwhile (the
    // server's active trip, a push tap) is what decides the screen, not the
    // snapshot read before.
    try {
      snapshot = await _reader();
    } catch (error) {
      AppLog.warning(
        'restore.snapshot_read_failed',
        extra: {'error': '$error'},
      );
    }
    // rider-67: the flag belongs to the ride that ended on this device. A
    // snapshot of another ride (one a push tap just adopted from the
    // server) is not that ride and is opened.
    final session = AppScope.instance.ride;
    if (session.suppressRestore &&
        snapshot?.rideId?.trim() == session.rideId?.trim()) {
      unawaited(RideSnapshotStore.clear());
      return null;
    }
    final next = surfaceFor(snapshot);
    if (next == showing) return null;
    final Widget page;
    if (next == RestoredSurface.home) {
      // Home goes on screen, so [showing] says home: state and screen never
      // disagree, and the next watch tick can still open a ride.
      showing = RestoredSurface.home;
      reportRestoreSurface(RestoredSurface.home.name);
      page = _gatedHome();
    } else {
      page = pageFor(snapshot);
    }
    onReplaceRoot?.call(page);
    return page;
  }
}

typedef RideSnapshotStoreReader = Future<RideSnapshot?> Function();
typedef RideRealtimeResync = Future<void> Function(String rideId);

class _RideRecoveryBarrier extends StatelessWidget {
  const _RideRecoveryBarrier();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF6F5F1),
      child: Center(
        child: Semantics(
          // rider-68: in the app language.
          label: L10n.current.restoringRide,
          child: const CircularProgressIndicator(),
        ),
      ),
    );
  }
}

class _AuthenticatedHomeGate extends StatefulWidget {
  const _AuthenticatedHomeGate({
    required this.hasSession,
    required this.sessionUnreadable,
  });

  final Future<bool> Function() hasSession;
  final bool Function() sessionUnreadable;

  @override
  State<_AuthenticatedHomeGate> createState() => _AuthenticatedHomeGateState();
}

/// UI-14: secure storage is read once per gate, not on every rebuild (and
/// again on a return to the front only after an unreadable read).
class _AuthenticatedHomeGateState extends State<_AuthenticatedHomeGate>
    with WidgetsBindingObserver {
  late Future<bool> _session = _read();
  bool _unreadable = false;

  Future<bool> _read() async {
    final signedIn = await widget.hasSession();
    _unreadable = !signedIn && widget.sessionUnreadable();
    return signedIn;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// RIDER-KEYCHAIN: Sign in shown only because the session could not be
  /// read is looked at again on the next return to the front.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_unreadable) return;
    setState(() => _session = _read());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _session,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const ColoredBox(
            color: Color(0xFFFFFFFF),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        // v0.18.195 (owner 2026-11-30): already signed in, the short
        // "Använd Face ID?" once on open (at most 2 offers per phone).
        return snapshot.data == true
            ? const BiometricAskOnOpen(child: Home())
            : const SignIn();
      },
    );
  }
}
