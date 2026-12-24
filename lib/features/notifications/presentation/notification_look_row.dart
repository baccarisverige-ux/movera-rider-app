import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/notifications/domain/notifications.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

/// One notice: its line icon, its words, when, and the blue dot of a new one.
class NotificationLookRow extends StatelessWidget {
  const NotificationLookRow(this.notice, {super.key, required this.onTap});

  final AppNotification notice;
  final VoidCallback onTap;

  RiderLineIcon get _icon {
    final payload = PushPayload(type: notice.kind, deepLink: notice.deepLink);
    if (payload.routedTicketId != null ||
        notice.kind == PushPayload.supportReplyKind) {
      return RiderLineIcon.chat;
    }
    if (notice.kind == PushPayload.refundKind ||
        PushPayload.opensWalletFor(notice.kind, notice.deepLink)) {
      return RiderLineIcon.wallet;
    }
    return notice.kind.contains('completed') || notice.kind == 'receipt'
        ? RiderLineIcon.receipt
        : RiderLineIcon.pin;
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
      style: RiderLineRow.titleStyleOf(
        notice.read ? FontWeight.w400 : FontWeight.w600,
      ),
    );
    final words = notice.subtitle.isEmpty
        ? null
        : Text(notice.subtitle, style: RiderRow.subtitleStyle);
    return RiderLineRow(
      onTap: onTap,
      icon: _icon,
      iconKey: notice.kind == PushPayload.refundKind
          ? const ValueKey('notification-refund')
          : null,
      words: [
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
