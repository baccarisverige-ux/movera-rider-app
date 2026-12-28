import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/notifications/domain/notice_rows.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The four pills under the title (approved picture
/// notification-page-support-6): the chosen one black, the others light
/// grey; Messages carries the red number of unread ones, none at zero. They
/// scroll sideways when they do not fit.
class NoticeChips extends StatelessWidget {
  const NoticeChips({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.unreadMessages,
  });

  final NoticeSection selected;
  final ValueChanged<NoticeSection> onSelect;
  final int unreadMessages;

  static const _red = Color(0xFFE8493F);
  static const _pill = 32.8;

  /// A pill is touched above and below it too.
  static const _touch = 48.0;

  static String label(AppLocalizations l10n, NoticeSection section) =>
      switch (section) {
        NoticeSection.all => l10n.noticeAll,
        NoticeSection.messages => l10n.supportMessages,
        NoticeSection.receipts => l10n.receiptsTitle,
        NoticeSection.promotions => l10n.polPromotionsTitle,
      };

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('notice-chips'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(RiderLook.side, 4.6, 10.8, 3.8),
    child: Row(
      children: [
        for (final section in NoticeSection.values) _chip(context, section),
      ],
    ),
  );

  Widget _chip(BuildContext context, NoticeSection section) {
    final l10n = context.l10n;
    final on = section == selected;
    final count = section == NoticeSection.messages ? unreadMessages : 0;
    final words = label(l10n, section);
    return Semantics(
      button: true,
      selected: on,
      label: count > 0 ? '$words, ${l10n.noticeUnreadCount(count)}' : words,
      onTap: () => onSelect(section),
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('notice-chip-${section.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(section),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: _touch,
            minWidth: _touch,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              0,
              (_touch - _pill) / 2,
              5.2,
              (_touch - _pill) / 2,
            ),
            child: Container(
              constraints: const BoxConstraints(minHeight: _pill),
              padding: const EdgeInsets.symmetric(
                horizontal: 12.2,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: on ? RiderLook.ink : RiderLook.card,
                borderRadius: BorderRadius.circular(40),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    words,
                    style: moveraFont(
                      fontSize: 14,
                      letterSpacing: 0,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on ? Colors.white : RiderLook.ink,
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 5.2),
                    _number(context, count),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _number(BuildContext context, int count) => Container(
    key: const ValueKey('notice-chip-unread'),
    // Round with large text too.
    constraints: BoxConstraints(
      minWidth: MediaQuery.textScalerOf(context).scale(16.6),
      minHeight: MediaQuery.textScalerOf(context).scale(16.6),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      color: _red,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: moveraFont(
          fontSize: 10.5,
          letterSpacing: 0,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    ),
  );
}
