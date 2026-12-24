import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// One notice: its sticker, its words, when, and the blue dot of a new one.
class NotificationLookRow extends StatelessWidget {
  const NotificationLookRow(this.notice, {super.key, required this.onTap});

  final AppNotification notice;
  final VoidCallback onTap;

  /// The feed in its own order, a card for each run of new or seen notices.
  static List<List<AppNotification>> groups(List<AppNotification> feed) {
    final out = <List<AppNotification>>[];
    for (final notice in feed) {
      if (out.isEmpty || out.last.first.read != notice.read) out.add([]);
      out.last.add(notice);
    }
    return out;
  }

  RiderSticker get _sticker {
    final payload = PushPayload(type: notice.kind, deepLink: notice.deepLink);
    if (notice.kind == PushPayload.refundKind) return RiderSticker.cash;
    if (payload.routedTicketId != null ||
        notice.kind == PushPayload.supportReplyKind) {
      return RiderSticker.chat;
    }
    if (PushPayload.opensWalletFor(notice.kind, notice.deepLink)) {
      return RiderSticker.wallet;
    }
    return RiderSticker.car;
  }

  @override
  Widget build(BuildContext context) {
    final when = Text(
      notice.time,
      textAlign: TextAlign.end,
      style: moveraFont(
        fontSize: 12,
        letterSpacing: 0,
        color: const Color(0xFF666B75),
      ),
    );
    // With large text the time goes under the words.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final dot = Semantics(
      label: context.l10n.notificationUnread,
      child: const DecoratedBox(
        decoration: BoxDecoration(
          color: Color(0xFF2F7FD6),
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(dimension: 20 / 3),
      ),
    );
    final title = Text(
      notice.title,
      style: notice.read
          ? RiderRow.titleStyle
          : RiderRow.titleStyle.copyWith(fontWeight: FontWeight.w600),
    );
    final words = notice.subtitle.isEmpty
        ? null
        : Text(notice.subtitle, style: RiderRow.subtitleStyle);
    return RiderFreeRow(
      minHeight: RiderRoomyRow.minHeight,
      onTap: onTap,
      leading: RiderRoomyRow.stickerOf(
        _sticker,
        key: notice.kind == PushPayload.refundKind
            ? const ValueKey('notification-refund')
            : null,
      ),
      children: [
        if (large)
          title
        else
          Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: when,
              ),
            ],
          ),
        if (words != null || !notice.read)
          Row(
            children: [
              Expanded(child: words ?? const SizedBox.shrink()),
              if (!notice.read) ...[const SizedBox(width: 10), dot],
            ],
          ),
        if (large) when,
      ],
    );
  }
}
