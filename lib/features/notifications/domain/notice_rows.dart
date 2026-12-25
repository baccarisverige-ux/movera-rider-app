import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';

/// The four sections of the Notification page (owner 2026-12-25).
enum NoticeSection { all, messages, receipts, promotions }

/// One row of the page: a notice, or the receipt of a ride.
class NoticeRow {
  const NoticeRow.notice(AppNotification this.notice) : ride = null;

  const NoticeRow.ride(Reservation this.ride) : notice = null;

  /// Null for a ride's own receipt.
  final AppNotification? notice;
  final Reservation? ride;

  static const _receipt = 'receipt';

  bool get isReceipt => notice == null || notice!.kind == _receipt;

  /// When the notice was sent, or the ride ended.
  DateTime? get at => notice == null ? ride!.scheduledPickupAt : notice!.at;

  /// The ride a receipt belongs to.
  String? get tripId {
    if (notice case final notice?) {
      return notice.rideId ??
          PushPayload(type: _receipt, deepLink: notice.deepLink).routedRideId;
    }
    return ride!.reservationId.replaceFirst('ondemand-', '');
  }
}

/// Which row stands in which section, and in what order.
abstract final class NoticeRows {
  /// Messages from support only: answers, and what a staff member wrote.
  static List<NoticeRow> messages(List<AppNotification> notices) => [
    for (final notice in notices)
      if (_isMessage(notice)) NoticeRow.notice(notice),
  ];

  static int unreadMessages(List<AppNotification> notices) =>
      notices.where((notice) => _isMessage(notice) && !notice.read).length;

  /// One row for every ride with a receipt, newest first. A receipt staff sent
  /// again takes the place of its ride's row.
  static List<NoticeRow> receipts(
    List<AppNotification> notices,
    List<Reservation> rides,
  ) {
    final known = <String>{};
    return _byTime([
      // Newest sent first, so of two for one ride the newest stands.
      for (final notice in notices)
        if (NoticeRow.notice(notice) case final row
            when row.isReceipt &&
                (known.add(row.tripId ?? '') || row.tripId == null))
          row,
      for (final ride in rides)
        if (_hasReceipt(ride))
          if (NoticeRow.ride(ride) case final row when known.add(row.tripId!))
            row,
    ]);
  }

  /// A finished ride, one that was ended early and paid, and a cancelled one
  /// with a fee that stands. None exists while the payment has failed.
  static bool _hasReceipt(Reservation ride) =>
      !ride.paymentFailed &&
      (ride.status.isCompleted ||
          ride.receiptTotal != null ||
          cancellationFee(ride) != null);

  /// The fee of a cancelled ride; null without one, or when it was paid back.
  static Money? cancellationFee(Reservation ride) =>
      switch (ride.cancellationFee) {
        final fee?
            when ride.status.isCancelled &&
                fee.isPositive &&
                !ride.noShowReversed =>
          fee,
        _ => null,
      };

  /// Everything but the messages, by time.
  static List<NoticeRow> all(
    List<AppNotification> notices,
    List<Reservation> rides,
  ) => _byTime([
    for (final notice in notices)
      if (!_isMessage(notice) && !NoticeRow.notice(notice).isReceipt)
        NoticeRow.notice(notice),
    ...receipts(notices, rides),
  ]);

  static bool _isMessage(AppNotification notice) =>
      notice.kind == PushPayload.supportReplyKind;

  /// Newest first; rows of the same moment keep their order.
  static List<NoticeRow> _byTime(List<NoticeRow> rows) {
    int newest((int, NoticeRow) a, (int, NoticeRow) b) {
      final at = a.$2.at, other = b.$2.at;
      final order = at == null || other == null ? 0 : other.compareTo(at);
      return order != 0 ? order : a.$1.compareTo(b.$1);
    }

    return [for (final (_, row) in rows.indexed.toList()..sort(newest)) row];
  }
}
