import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/push_permission_primer.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/notifications/presentation/notification_look_row.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/notifications/application/card_debt_notice.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({
    super.key,
    this.controller,
    this.openRide,
    this.openHistory,
    this.openRefund,
    this.openWallet,
    this.openSupport,
  });

  final NotificationsController? controller;
  final NotificationRideOpener? openRide;

  /// BQ-V39: opens a trip's waiting refund (kind refund); the app's
  /// [openRefundFromNotification] without.
  final NotificationRideOpener? openRefund;

  /// Opens the Wallet; the app's [openWalletFromNotification] without.
  final Future<bool> Function()? openWallet;

  /// Job 19, N2: opens a support answer's ticket; the app's
  /// [openSupportTicketFromNotification] without.
  final NotificationRideOpener? openSupport;

  /// Whether the waiting refund of [trip] opened; false also when the
  /// refunds cannot be read.
  Future<bool> _refundOpened(String trip) async {
    try {
      return await (openRefund ?? openRefundFromNotification)(trip);
    } catch (error) {
      AppLog.warning(
        'notifications.refund_open_failed',
        extra: {'tripId': trip, 'error': '$error'},
      );
      return false;
    }
  }

  /// Where a tap on an ended ride goes (FLOW-18); defaults to Ride History.
  final void Function(BuildContext context)? openHistory;

  @override
  Widget build(BuildContext context) {
    final notificationController =
        controller ?? NotificationsController(fetch: _serverFetch());
    _ServerRead.once(notificationController);

    return RiderPageFrame(
      backLabel: context.l10n.back,
      onBack: () => Navigator.pop(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RiderPageHead(
            title: context.l10n.notification,
            sticker: RiderSticker.bell,
          ),
          PushStatusBanner(gate: AppScope.instance.pushPermission),
          Expanded(
            child: StreamBuilder<List<AppNotification>>(
              stream: notificationController.watch(),
              initialData: notificationController.feed(),
              // rider-r5-45: the stream only says when to rebuild; the
              // feed is read on every build, so its time labels follow a
              // language switch instead of the last emitted copy.
              builder: (context, _) {
                final items = notificationController.feed();
                if (items.isEmpty) {
                  return MoveraEmptyState(
                    riderLook: true,
                    icon: Icons.notifications_none_rounded,
                    title: context.l10n.allCaughtUp,
                    message: context.l10n.notificationsEmptyBody,
                  );
                }
                final groups = NotificationLookRow.groups(items);
                return ListView.builder(
                  padding: EdgeInsets.only(
                    top: 10,
                    bottom: RiderPageFrame.end(context),
                  ),
                  itemCount: groups.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 32 / 3),
                    child: RiderRowCard(
                      lineStart: RiderRoomyRow.lineStart,
                      children: [
                        for (final notification in groups[index])
                          NotificationLookRow(
                            notification,
                            onTap: () => _open(
                              context,
                              notificationController,
                              notification,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _open(
    BuildContext context,
    NotificationsController notificationController,
    AppNotification notification,
  ) async {
    notificationController.markRead(notification.messageId);
    // BQ-V39 (Q-M4): a refund notice opens the
    // choice of where its waiting refund goes.
    if (notification.kind == PushPayload.refundKind) {
      final trip =
          notification.rideId ??
          PushPayload(
            type: PushPayload.refundKind,
            deepLink: notification.deepLink,
          ).routedRefundTripId;
      if (trip != null && await _refundOpened(trip)) {
        return;
      }
      // Nothing waits any more: the Wallet.
      if (await (openWallet ?? openWalletFromNotification)()) {
        return;
      }
      if (!context.mounted) return;
    }
    // Job 19, N2: a support answer opens its ticket.
    final ticketId = PushPayload(
      type: notification.kind,
      deepLink: notification.deepLink,
    ).routedTicketId;
    if (ticketId != null) {
      await (openSupport ?? openSupportTicketFromNotification)(ticketId);
      return;
    }
    // v0.18.228 (debtWallet.notices): a card debt
    // notice opens the Wallet.
    if (PushPayload.opensWalletFor(notification.kind, notification.deepLink) &&
        await (openWallet ?? openWalletFromNotification)()) {
      return;
    }
    if (!context.mounted) return;
    final rideId = notificationRideTarget(
      rideId: notification.rideId,
      deepLink: notification.deepLink,
    );
    if (rideId == null) return;
    await openNotificationRide(
      context,
      rideId,
      open: openRide,
      onEnded: () => (openHistory ?? _openHistory)(context),
    );
  }

  static void _openHistory(BuildContext context) {
    Navigator.of(context).push(RightToLeftTransition(rideHistoryScreen()));
  }
}

/// The signed-in rider's `GET`, or null before the app scope exists.
Future<Map<String, dynamic>> Function(String)? _serverFetch() {
  try {
    final scope = AppScope.instance;
    final api = scope.api;
    if (!api.contractWire) return null;
    return (path) async {
      // Signed out: nothing to read.
      if ((await scope.tokens.readAccess()) == null) return const {};
      return api.get(path);
    };
  } catch (_) {
    return null;
  }
}

/// One server read per opening of the screen (v0.18.14 account language).
abstract final class _ServerRead {
  static NotificationsController? _last;
  static DateTime? _at;

  static void once(NotificationsController controller) {
    final now = DateTime.now();
    if (identical(_last, controller) ||
        (_at != null && now.difference(_at!) < const Duration(seconds: 2))) {
      return;
    }
    _last = controller;
    _at = now;
    controller.refreshFromServer();
  }
}
