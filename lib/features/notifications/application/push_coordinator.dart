import 'dart:async';

import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';

typedef RidePushOpener = Future<bool> Function(String rideId);
typedef NotificationsPushOpener = void Function();

/// v0.18.53 §75: opens the support ticket a support_reply push names.
/// Returns false when nothing could be opened (the list opens instead).
typedef SupportPushOpener = Future<bool> Function(String ticketId);

/// BQ-V39: opens the waiting refund of a trip (kind refund). Returns false
/// when no refund of that trip waits (the list opens instead).
typedef RefundPushOpener = Future<bool> Function(String tripId);

class PushCoordinator {
  PushCoordinator({
    required PushService push,
    required RidePushOpener openRide,
    required NotificationsPushOpener openNotifications,
    RidePushOpener? openReceipt,
    SupportPushOpener? openSupport,
    RefundPushOpener? openRefund,
    Future<bool> Function()? openWallet,
    Future<bool> Function()? openFaceId,
    NotificationsController? notifications,
  }) : _push = push,
       _openFaceId = openFaceId,
       _openRide = openRide,
       _openReceipt = openReceipt ?? openRide,
       _openSupport = openSupport,
       _openRefund = openRefund,
       _openWallet = openWallet,
       _openNotifications = openNotifications,
       _notifications = notifications ?? NotificationsController();

  final PushService _push;
  final RidePushOpener _openRide;

  /// Opens the receipt of a trip (kind receipt); without it, its ride.
  final RidePushOpener _openReceipt;
  final SupportPushOpener? _openSupport;
  final RefundPushOpener? _openRefund;

  /// P3 (v0.18.228 debtWallet.notices): the card debt notices open the Wallet.
  final Future<bool> Function()? _openWallet;

  /// v0.18.195 (`contract.json#biometricSignIn.invitePush`): the one-time
  /// Face ID push (kind biometric_invite) opens the Face ID choice screen.
  final Future<bool> Function()? _openFaceId;
  final NotificationsPushOpener _openNotifications;
  final NotificationsController _notifications;

  StreamSubscription<PushPayload>? _foregroundSub;
  StreamSubscription<PushPayload>? _openedSub;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    _foregroundSub = _push.foregroundMessages.listen(
      _handleForeground,
      onError: (Object error, StackTrace stack) {
        AppLog.error(
          'push.foreground_dispatch_failed',
          error: error,
          stackTrace: stack,
        );
      },
    );
    _openedSub = _push.openedMessages.listen(
      (payload) => unawaited(_handleOpened(payload)),
      onError: (Object error, StackTrace stack) {
        AppLog.error(
          'push.opened_dispatch_failed',
          error: error,
          stackTrace: stack,
        );
      },
    );

    final initial = await _push.takeInitialMessage();
    if (initial != null) {
      await _handleOpened(initial);
    }
  }

  void _handleForeground(PushPayload payload) {
    // v0.18.56 §78: an incoming-call push is no Notifications row.
    if (!payload.isIncomingCall) _notifications.ingest(payload, read: false);
    // Job 19, N6: an open support page reads its ticket again.
    final ticketId = payload.routedTicketId;
    if (ticketId != null) SupportUpdates.ticketAnswered(ticketId);
    _keepRideCheck(payload);
    AppLog.info(
      'push.foreground',
      extra: {'type': payload.type, 'rideId': payload.routedRideId ?? ''},
    );
  }

  /// Plan job 19: a blocked rider's phone cannot read the trip, so the
  /// blocked screen opens the card from the push itself.
  void _keepRideCheck(PushPayload payload) {
    if (payload.rideCheck != null) RideCheckController.pushed.value = payload;
  }

  Future<void> _handleOpened(PushPayload payload) async {
    // rider-r5-44: the OS tray outlives a sign-out. A notification sent
    // before this rider signed in on the device is the previous rider's:
    // it never enters this rider's feed or routing.
    final sentAt = payload.sentAt;
    final started = sentAt == null
        ? null
        : await UserDataWipe.sessionStartedAt();
    if (sentAt != null && started != null && sentAt.isBefore(started)) {
      AppLog.info('push.opened_before_session', extra: {'type': payload.type});
      return;
    }
    if (!payload.isIncomingCall) _notifications.ingest(payload, read: true);
    _keepRideCheck(payload);

    final openFaceId = _openFaceId;
    if (openFaceId != null &&
        (payload.type == 'biometric_invite' ||
            payload.deepLink?.trim() == 'movera://face-id')) {
      if (await openFaceId()) return;
    }

    final rideId = payload.routedRideId;
    if (payload.destination == PushDestination.ride && rideId != null) {
      try {
        final handled = payload.isReceipt
            ? await _openReceipt(rideId)
            : await _openRide(rideId);
        if (handled) return;
      } catch (error, stack) {
        AppLog.error(
          'push.ride_open_failed',
          error: error,
          stackTrace: stack,
          extra: {'rideId': rideId},
        );
      }
    }

    final ticketId = payload.routedTicketId;
    final openSupport = _openSupport;
    if (payload.destination == PushDestination.support &&
        ticketId != null &&
        openSupport != null) {
      try {
        final handled = await openSupport(ticketId);
        if (handled) return;
      } catch (error, stack) {
        AppLog.error(
          'push.support_open_failed',
          error: error,
          stackTrace: stack,
          extra: {'ticketId': ticketId},
        );
      }
    }

    final refundTrip = payload.routedRefundTripId;
    final openRefund = _openRefund;
    if (payload.destination == PushDestination.refund &&
        refundTrip != null &&
        openRefund != null) {
      try {
        final handled = await openRefund(refundTrip);
        if (handled) return;
      } catch (error, stack) {
        AppLog.error(
          'push.refund_open_failed',
          error: error,
          stackTrace: stack,
          extra: {'tripId': refundTrip},
        );
      }
    }

    final openWallet = _openWallet;
    // L-REFUND-TAP-FALLBACK: a refund that no longer waits is in the Wallet.
    if ((payload.destination == PushDestination.wallet ||
            payload.destination == PushDestination.refund) &&
        openWallet != null) {
      try {
        if (await openWallet()) return;
      } catch (error, stack) {
        AppLog.error(
          'push.wallet_open_failed',
          error: error,
          stackTrace: stack,
        );
      }
    }

    _openNotifications();
  }

  Future<void> stop() async {
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _foregroundSub = null;
    _openedSub = null;
    _started = false;
  }
}
