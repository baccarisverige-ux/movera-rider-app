import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';
import 'package:movera_rider/features/history/application/on_demand_history_controller.dart';
import 'package:movera_rider/features/history/presentation/ride_receipt_page.dart';
import 'package:movera_rider/features/notifications/application/receipts_feed.dart';
import 'package:movera_rider/features/notifications/domain/notice_rows.dart';
import 'package:movera_rider/features/notifications/presentation/notice_chips.dart';
import 'package:movera_rider/features/notifications/presentation/notice_section_parts.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/shared/design_system/movera_loader.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/push_permission_primer.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/notifications/presentation/notification_look_row.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/notifications/application/card_debt_notice.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({
    super.key,
    this.controller,
    this.openRide,
    this.openHistory,
    this.openRefund,
    this.openWallet,
    this.openSupport,
    this.readRides,
    this.openReceipt,
    this.pushGate,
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

  /// Where a tap on an ended ride goes (FLOW-18); defaults to Ride History.
  final void Function(BuildContext context)? openHistory;

  /// One page of the rider's past rides, for the receipts (tests give
  /// their own); the Rides page's own without.
  final RidePageReader? readRides;

  /// Opens a receipt; the app's [RideReceiptPage] without.
  final void Function(BuildContext context, NoticeRow row)? openReceipt;

  /// Behind the grey bell card; the app's own without.
  final PushPermissionGate? pushGate;

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late final NotificationsController _notices =
      widget.controller ?? NotificationsController(fetch: _serverFetch());
  late final _receipts = ReceiptsFeed(read: widget.readRides);
  late final StreamSubscription<void> _rideEnded;
  NoticeSection _section = NoticeSection.all;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _receipts.addListener(_changed);
    _receipts.load();
    _rideEnded = const OnDemandHistoryController().changes.listen(
      (_) => _receipts.readNew(),
    );
    _load();
  }

  @override
  void dispose() {
    _rideEnded.cancel();
    _receipts.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// One server read per opening of the screen (v0.18.14 account language).
  Future<void> _load() async {
    final read = await _notices.refreshFromServer();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = !read;
    });
  }

  void _retryNotices() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => RiderFixedTopPage(
    title: context.l10n.notification,
    backLabel: context.l10n.back,
    onBack: () => Navigator.pop(context),
    child: StreamBuilder<List<AppNotification>>(
      stream: _notices.watch(),
      // rider-r5-45: the stream only says when to rebuild; the
      // feed is read on every build, so its time labels follow a
      // language switch instead of the last emitted copy.
      builder: (context, _) {
        final notices = _notices.feed();
        return Padding(
          padding: EdgeInsets.only(top: RiderFixedTopPage.over(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NoticeChips(
                selected: _section,
                onSelect: (section) => setState(() => _section = section),
                unreadMessages: NoticeRows.unreadMessages(notices),
              ),
              Expanded(child: _list(context, notices)),
            ],
          ),
        );
      },
    ),
  );

  Widget _list(BuildContext context, List<AppNotification> notices) {
    final rows = switch (_section) {
      NoticeSection.all => NoticeRows.all(notices, _receipts.rides),
      NoticeSection.messages => NoticeRows.messages(notices),
      NoticeSection.receipts => NoticeRows.receipts(notices, _receipts.rides),
      NoticeSection.promotions => const <NoticeRow>[],
    };
    // A receipt sent again is a notice, but its ride is read on its own.
    final ofNotices =
        _section == NoticeSection.all || _section == NoticeSection.messages;
    final ofRides =
        _section == NoticeSection.all || _section == NoticeSection.receipts;
    final loading = (ofNotices && _loading) || (ofRides && _receipts.loading);
    final noticesFailed = ofNotices && _failed;
    final receiptsFailed = ofRides && _receipts.failed;
    final foot = <Widget>[
      if (noticesFailed)
        NoticeLoadFailed(
          context.l10n.noticeLoadFailed,
          key: const ValueKey('notices-failed'),
          onRetry: _retryNotices,
        ),
      if (receiptsFailed)
        NoticeLoadFailed(
          context.l10n.noticeReceiptsLoadFailed,
          key: const ValueKey('receipts-failed'),
          onRetry: _receipts.load,
        )
      else if (ofRides && !_receipts.loading && _receipts.more)
        // Built only when the list nears its end: the older rides are read.
        NoticeReadOn(key: ValueKey(_receipts.rides.length), _receipts.load)
      else if (loading)
        rows.isEmpty
            ? const MoveraLoader(key: ValueKey('notices-loading'))
            : const NoticeLoading(),
    ];
    final empty = rows.isEmpty && foot.isEmpty;
    return ListView.builder(
      key: PageStorageKey(_section),
      padding: EdgeInsets.only(bottom: RiderPageFrame.end(context)),
      itemCount: rows.length + 1,
      itemBuilder: (context, index) {
        final item = index < rows.length
            ? _row(context, rows[index])
            : empty
            ? NoticeSectionEmpty(_section)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: foot,
              );
        if (index > 0 || _section != NoticeSection.all) return item;
        // The grey bell card stands only here; with the first row, because a
        // list drops an item of no height, and the card may come later.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PushStatusBanner(
              gate: widget.pushGate ?? AppScope.instance.pushPermission,
            ),
            item,
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, NoticeRow row) {
    if (!row.isReceipt) {
      final notice = row.notice!;
      return NotificationLookRow(
        notice,
        onTap: () => _open(context, _notices, notice),
      );
    }
    final l10n = context.l10n;
    final ride = row.ride;
    final at = row.at;
    return NotificationLookRow(
      AppNotification(
        kind: 'receipt',
        title: row.notice?.title ?? l10n.noticeReceiptTitle,
        subtitle: ride == null
            ? row.notice!.subtitle
            : l10n.noticeReceiptBody(
                _notices.dayOf(ride.scheduledPickupAt),
                receiptRowAmount(ride),
              ),
        time: at == null ? '' : _notices.dayLabel(at),
        // A receipt is nothing to have read: no dot.
        read: true,
      ),
      onTap: () => _openReceipt(context, row),
    );
  }

  void _openReceipt(BuildContext context, NoticeRow row) {
    _notices.markRead(row.notice?.messageId);
    final open = widget.openReceipt;
    if (open != null) return open(context, row);
    final tripId = row.tripId;
    if (tripId == null) return;
    guardedPush(
      context,
      RightToLeftTransition(RideReceiptPage(tripId: tripId, ride: row.ride)),
    );
  }

  /// Whether the waiting refund of [trip] opened; false also when the
  /// refunds cannot be read.
  Future<bool> _refundOpened(String trip) async {
    try {
      return await (widget.openRefund ?? openRefundFromNotification)(trip);
    } catch (error) {
      AppLog.warning(
        'notifications.refund_open_failed',
        extra: {'tripId': trip, 'error': '$error'},
      );
      return false;
    }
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
      if (await (widget.openWallet ?? openWalletFromNotification)()) {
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
      await (widget.openSupport ?? openSupportTicketFromNotification)(ticketId);
      return;
    }
    // v0.18.228 (debtWallet.notices): a card debt
    // notice opens the Wallet.
    if (PushPayload.opensWalletFor(notification.kind, notification.deepLink) &&
        await (widget.openWallet ?? openWalletFromNotification)()) {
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
      open: widget.openRide,
      onEnded: () => (widget.openHistory ?? _openHistory)(context),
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

/// What the row of [ride]'s receipt says: the receipt's own amount.
@visibleForTesting
String receiptRowAmount(Reservation ride) =>
    switch (NoticeRows.cancellationFee(ride) ?? ride.receiptTotal) {
      final paid? => ReservationFormat.money(paid),
      _ => ReservationFormat.price(ride),
    };
