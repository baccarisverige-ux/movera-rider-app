import 'dart:async';

import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/logging/app_log.dart';

import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/history/presentation/ride_receipt_page.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/features/wallet/presentation/refund_choice_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

typedef NotificationRideOpener = Future<bool> Function(String rideId);

/// Routes that already show the live ride; opening that ride's notification
/// keeps them (and their chat, rating or tip in progress) instead of
/// rebuilding the ride at the root.
const _rideStageRoutes = {
  AppRoutes.findingDriver,
  AppRoutes.waitingForDriver,
  AppRoutes.rideCompleted,
};

bool _rideOpenBusy = false;
bool _rowTapBusy = false;

/// True when nothing may open over the current screen: Sign in (or the new
/// rider name step) is the root, or a signed-in build has no session.
Future<bool> navigationBlockedBySignIn() async {
  if (RideRestoreCoordinator.instance.authRootShowing) return true;
  if (!AppEnv.current.authRequired) return false;
  final tokens = AppScope.instance.tokens;
  final access = await tokens.readAccess();
  final refresh = await tokens.readRefresh();
  return access?.isNotEmpty != true || refresh?.isNotEmpty != true;
}

/// RIDER-KEYCHAIN: an open asked for while the session could not be read
/// (iOS, before the first unlock after a restart). It is kept, not
/// dropped, and performed on the next return to the front once the session
/// reads. Only the latest one is kept.
Future<bool> Function()? _heldOpen;

@visibleForTesting
bool get debugHasHeldOpen => _heldOpen != null;

@visibleForTesting
void debugClearHeldOpen() => _heldOpen = null;

/// True when the session is not missing but unreadable.
bool _sessionUnreadable() =>
    RideRestoreCoordinator.instance.signInWhileUnreadable ||
    tokensUnreadable(AppScope.instance.tokens);

/// [navigationBlockedBySignIn], and when that is only an unreadable
/// session, [again] is kept for [replayHeldNotificationOpen].
Future<bool> blockedOrHeld(Future<bool> Function() again) async {
  if (!await navigationBlockedBySignIn()) return false;
  if (_sessionUnreadable()) {
    _heldOpen = again;
    AppLog.info('push.open_held', extra: {'cause': 'keychain_unreadable'});
  }
  return true;
}

/// Performs an open kept by [blockedOrHeld], once nothing blocks it.
Future<void> replayHeldNotificationOpen() async {
  final held = _heldOpen;
  if (held == null) return;
  if (await navigationBlockedBySignIn()) {
    // Still unreadable: kept. Signed out for real: dropped, as before.
    if (!_sessionUnreadable()) _heldOpen = null;
    return;
  }
  if (!identical(_heldOpen, held)) return;
  _heldOpen = null;
  AppLog.info('push.open_replayed');
  await held();
}

/// The route currently on top. popUntil stops at once when the predicate is
/// true for the top route, so nothing is popped.
Route<dynamic>? _topRoute(NavigatorState nav) {
  Route<dynamic>? top;
  nav.popUntil((route) {
    top = route;
    return true;
  });
  return top;
}

/// Pushes the page named [name] unless Sign in is showing or that page is
/// already on top. Returns false when nothing can be opened.
///
/// A booked ride's page shows one [ride]: only the page of that very ride
/// counts as open already; the page of another one on top is replaced.
bool pushPageOnce(Widget Function() page, String name, {String? ride}) {
  final nav = moveraNavigatorKey.currentState;
  if (nav == null) return false;
  if (RideRestoreCoordinator.instance.authRootShowing) return false;
  final top = _topRoute(nav);
  final open = top != null && top.settings.name == name;
  if (open &&
      (ride == null ||
          top.settings.arguments == ride ||
          UpcomingReservationPage.rideOn(top) == ride)) {
    return true;
  }
  final route = RightToLeftTransition<void>(
    page(),
    settings: RouteSettings(name: name, arguments: ride),
  );
  unawaited(open ? nav.pushReplacement(route) : nav.push(route));
  return true;
}

/// v0.18.53 §75 (support.answerPush): a support_reply push opens its ticket
/// thread (movera://support/{ticketId}). Returns false when the ticket API
/// is not served on this build, so the Notifications list opens instead.
Future<bool> openSupportTicketFromNotification(String ticketId) async {
  final id = ticketId.trim();
  if (id.isEmpty) return false;
  await RideRestoreCoordinator.instance.firstRootResolved;
  // Handled on purpose: nothing opens over Sign in.
  if (await blockedOrHeld(() => openSupportTicketFromNotification(id))) {
    return true;
  }
  final repository = SupportTicketRepository();
  if (!repository.available) return false;
  // Job 19, F2: a blocked rider's pages stand above the blocked screen.
  final nav = ModerationGate.pages ?? moveraNavigatorKey.currentState;
  if (nav == null) return false;
  // Job 19, N7: only this very ticket counts as open already, and it is read
  // again; another ticket opens on top.
  final top = _topRoute(nav)?.settings;
  if (top?.name == AppRoutes.supportTicket && top?.arguments == id) {
    SupportUpdates.ticketAnswered(id);
    return true;
  }
  unawaited(
    nav.push<void>(
      RightToLeftTransition(
        supportTicketThreadScreen(ticketId: id, repository: repository),
        settings: RouteSettings(name: AppRoutes.supportTicket, arguments: id),
      ),
    ),
  );
  return true;
}

/// BQ-V39 (Q-M4): a refund notice (kind refund) opens the choice of where
/// the trip's waiting refund goes, read from GET /rider/refunds. Returns
/// false when no refund of [tripId] waits (already chosen, a card refund
/// that goes back to the card, or the refunds API is not served on this
/// build), so the caller falls back.
Future<bool> openRefundFromNotification(
  String tripId, {
  RiderRefundsRepository? repository,
}) async {
  final id = tripId.trim();
  if (id.isEmpty) return false;
  await RideRestoreCoordinator.instance.firstRootResolved;
  // Handled on purpose: nothing opens over Sign in.
  if (await blockedOrHeld(
    () => openRefundFromNotification(id, repository: repository),
  )) {
    return true;
  }
  final repo = repository ?? RiderRefundsRepository();
  if (!repo.available) return false;
  // C1: a card refund (destination card) goes back to the card; it never
  // opens the choice page. Only a refund that still waits does.
  final waiting = [
    for (final refund in await repo.waiting(tripId: id))
      if (!refund.toCard) refund,
  ];
  if (waiting.isEmpty) return false;
  return pushPageOnce(
    () => RefundChoicePage(refund: waiting.first, repository: repo),
    AppRoutes.refundChoice,
  );
}

/// Opens what a ride notification points at. Returns false when there is
/// nothing to open (the ride has ended or is not this rider's current ride).
Future<bool> openRideFromNotification(String rideId) async {
  final expected = rideId.trim();
  if (expected.isEmpty) return false;
  // NAV-15: on a cold start from a push, let the gate's first restore land
  // before resuming, so the ride is not built twice (or over Sign in).
  await RideRestoreCoordinator.instance.firstRootResolved;
  // Handled on purpose: neither the ride nor the notification list may open
  // over Sign in.
  if (await blockedOrHeld(() => openRideFromNotification(expected))) {
    return true;
  }
  // A second tap or push while the first is still resyncing would pop and
  // swap the stack twice.
  if (_rideOpenBusy) return true;
  _rideOpenBusy = true;
  try {
    return await _openRide(expected);
  } finally {
    _rideOpenBusy = false;
  }
}

Future<bool> _openRide(String expected) async {
  await AppScope.instance.rideRealtime.reconnectAndResync(expected);

  // ARCH-12: a push for a ride this device never saved (second device,
  // cleared storage) asks the server for the rider's active trip.
  final snapshot =
      await RideSnapshotStore.read() ??
      await RideRestoreCoordinator.instance.adoptServerActiveTrip(
        expectedRideId: expected,
      );
  if (snapshot == null || snapshot.rideId?.trim() != expected) {
    // The phone holds another ride, or none: only the server knows whether
    // this one is over.
    return await _openReservation(expected) ||
        await RideRestoreCoordinator.instance.openRideGoing(rideId: expected);
  }

  final surface = RideRestoreCoordinator.instance.surfaceFor(snapshot);
  // Another ride owns the visible search, or what is saved is over or old:
  // the server says which ride is going.
  final owner = FindingDriverController.active?.ownedRideId;
  if (surface == RestoredSurface.home ||
      (owner != null && owner.isNotEmpty && owner != expected)) {
    return RideRestoreCoordinator.instance.openRideGoing(rideId: expected);
  }

  final nav = moveraNavigatorKey.currentState;
  if (nav != null && nav.canPop()) {
    // Close only what sits above the ride. If the ride's own screen is in
    // the stack it stays mounted, with whatever the rider was doing on it.
    Route<dynamic>? kept;
    nav.popUntil((route) {
      final stop =
          route.isFirst || _rideStageRoutes.contains(route.settings.name);
      if (stop) kept = route;
      return stop;
    });
    if (kept != null && !kept!.isFirst) return true;
    await WidgetsBinding.instance.endOfFrame;
  }

  await RideRestoreCoordinator.instance.resumeIfNeeded();
  return true;
}

/// A tap on a phone notice about a ride does what its row in the app does
/// ([openNotificationRide]): an ended ride says so and Rides opens.
Future<bool> openRideFromPush(
  String rideId, {
  NotificationRideOpener open = openRideFromNotification,
  Widget Function() rides = rideHistoryScreen,
}) async {
  await RideRestoreCoordinator.instance.firstRootResolved;
  if (await blockedOrHeld(
    () => openRideFromPush(rideId, open: open, rides: rides),
  )) {
    return true;
  }
  if (await open(rideId)) return true;
  final context = moveraNavigatorKey.currentContext;
  if (context == null || !context.mounted) return false;
  if (!pushPageOnce(rides, AppRoutes.rides)) return false;
  MoveraToast.show(context, context.l10n.notificationRideEnded);
  return true;
}

/// A tap on the phone notice of a receipt opens that receipt, as its row in
/// the app does.
Future<bool> openReceiptFromPush(String tripId) async {
  await RideRestoreCoordinator.instance.firstRootResolved;
  if (await blockedOrHeld(() => openReceiptFromPush(tripId))) return true;
  final nav = moveraNavigatorKey.currentState;
  if (nav == null) return false;
  final top = _topRoute(nav)?.settings;
  if (top?.name == AppRoutes.receipt && top?.arguments == tripId) return true;
  unawaited(
    nav.push<void>(
      RightToLeftTransition(
        RideReceiptPage(tripId: tripId),
        settings: RouteSettings(name: AppRoutes.receipt, arguments: tripId),
      ),
    ),
  );
  return true;
}

/// Tests only: the booked rides [openRideFromNotification] looks in
/// (default AppScope.instance.reservations).
@visibleForTesting
ReservationController? debugNotificationReservations;

/// Scheduled rides never write the live-ride snapshot; their notifications
/// open the reservation instead.
///
/// L-CONFIRM-CARD-BUTTON: a booked ride the app has not loaded yet (the app
/// was closed when "Confirm your card" was tapped) is read from the server
/// first; its page then shows the "Confirm card" button.
Future<bool> _openReservation(String id) async {
  if (id.startsWith('ondemand-')) return false;
  final reservations =
      debugNotificationReservations ?? AppScope.instance.reservations;
  var reservation = reservations.byId(id);
  if (reservation == null && reservations.serverBacked) {
    try {
      await reservations.refresh(now: true);
    } catch (error) {
      AppLog.warning(
        'notification.reservation_read',
        extra: {'error': '$error'},
      );
    }
    reservation = reservations.byId(id);
  }
  if (reservation == null) return false;
  final reservationId = reservation.reservationId;
  return pushPageOnce(
    () => UpcomingReservationPage(
      reservationId: reservationId,
      controller: debugNotificationReservations,
    ),
    AppRoutes.reservationUpcoming,
    ride: reservationId,
  );
}

/// A notification row tap: one open at a time, and a short note when the
/// ride can no longer be opened instead of an inert row.
///
/// FLOW-18: an ended ride then opens where it is kept ([onEnded], the
/// Ride History page from the Notifications screen) instead of nothing.
Future<void> openNotificationRide(
  BuildContext context,
  String rideId, {
  NotificationRideOpener? open,
  VoidCallback? onEnded,
}) async {
  if (_rowTapBusy) return;
  _rowTapBusy = true;
  try {
    final opened = await (open ?? openRideFromNotification)(rideId);
    if (!opened && context.mounted) {
      MoveraToast.show(context, context.l10n.notificationRideEnded);
      onEnded?.call();
    }
  } finally {
    _rowTapBusy = false;
  }
}

String? notificationRideTarget({String? rideId, String? deepLink}) {
  final direct = rideId?.trim();
  if (direct?.isNotEmpty == true) return direct;

  final link = deepLink?.trim();
  if (link == null || link.isEmpty) return null;
  final uri = Uri.tryParse(link);
  // Every trip link the server spells (as PushPayload reads them):
  // movera://ride/{id}, and since 0.18.49 movera[-rider]://trips/{id}
  // (card_confirm_needed: movera-rider://trips/{tripId}).
  if (uri == null ||
      !const {'movera', 'movera-rider'}.contains(uri.scheme) ||
      !const {'ride', 'trip', 'trips'}.contains(uri.host)) {
    return null;
  }
  if (uri.pathSegments.length != 1) return null;
  final id = uri.pathSegments.single.trim();
  return id.isEmpty ? null : id;
}
