import 'package:flutter/material.dart';
import 'package:movera_rider/features/notifications/domain/notice_rows.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// Nothing in this section yet, in the page's own empty look.
class NoticeSectionEmpty extends StatelessWidget {
  const NoticeSectionEmpty(this.section, {super.key});

  final NoticeSection section;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (title, message) = switch (section) {
      NoticeSection.all => (l10n.allCaughtUp, l10n.noticeAllEmptyBody),
      NoticeSection.messages => (
        l10n.noticeMessagesEmpty,
        l10n.noticeMessagesEmptyBody,
      ),
      NoticeSection.receipts => (
        l10n.noticeReceiptsEmpty,
        l10n.noticeReceiptsEmptyBody,
      ),
      NoticeSection.promotions => (
        l10n.noticePromotionsEmpty,
        l10n.noticePromotionsEmptyBody,
      ),
    };
    return MoveraEmptyState(
      key: ValueKey('notice-empty-${section.name}'),
      drawing: RiderSticker.bell.asset,
      title: title,
      message: message,
    );
  }
}

/// A part of the page that could not be read; what was read stays above it.
class NoticeLoadFailed extends StatelessWidget {
  const NoticeLoadFailed(this.title, {super.key, required this.onRetry});

  final String title;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MoveraEmptyState(
    drawing: RiderPlainDrawing.warning.asset,
    title: title,
    message: context.l10n.walletHistoryLoadFailedBody,
    actionLabel: context.l10n.retry,
    onAction: onRetry,
    compact: true,
  );
}

class NoticeLoading extends StatelessWidget {
  const NoticeLoading({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('notices-loading'),
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Center(
      child: SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: RiderLook.ink,
          semanticsLabel: context.l10n.loaderTitle,
        ),
      ),
    ),
  );
}

/// The end of a list with more on the server: shown means read on.
class NoticeReadOn extends StatefulWidget {
  const NoticeReadOn(this.read, {super.key});

  final VoidCallback read;

  @override
  State<NoticeReadOn> createState() => _NoticeReadOnState();
}

class _NoticeReadOnState extends State<NoticeReadOn> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.read();
    });
  }

  @override
  Widget build(BuildContext context) => const NoticeLoading();
}
