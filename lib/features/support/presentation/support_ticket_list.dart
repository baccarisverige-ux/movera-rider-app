part of 'support_tickets.dart';

/// Contract v0.9.0 (owner, 2026-10-27): the rider's support tickets and
/// Movera's answers, read from movera-server.
class SupportTicketList extends StatefulWidget {
  const SupportTicketList({super.key, this.repository});

  final SupportTicketRepository? repository;

  @override
  State<SupportTicketList> createState() => _SupportTicketListState();
}

class _SupportTicketListState extends State<SupportTicketList>
    with _SupportRead<SupportTicketList, List<SupportTicketView>> {
  late final SupportTicketRepository _repo =
      widget.repository ?? SupportTicketRepository();

  @override
  Future<List<SupportTicketView>> _fetch() => _repo.mine();

  void _retry() {
    setState(() => _failedToLoad = false);
    unawaited(_read());
  }

  /// The ticket may have changed on its own page: read again on return.
  Future<void> _open(SupportTicketView ticket) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        // Named as a push names it, so a push for this ticket finds it open.
        settings: RouteSettings(
          name: AppRoutes.supportTicket,
          arguments: ticket.id,
        ),
        builder: (_) =>
            SupportTicketThread(ticketId: ticket.id, repository: _repo),
      ),
    );
    if (mounted) unawaited(_read());
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tickets = _shown;
    if (tickets == null) {
      if (!_failedToLoad) {
        return const Center(child: CircularProgressIndicator());
      }
      return Column(
        key: const ValueKey('support-tickets-error'),
        children: [
          Text(l.supportTicketsFailed),
          TextButton(onPressed: _retry, child: Text(l.retry)),
        ],
      );
    }
    if (tickets.isEmpty) {
      return Text(
        l.supportTicketsEmpty,
        key: const ValueKey('support-tickets-empty'),
      );
    }
    return Column(
      key: const ValueKey('support-tickets'),
      children: [
        for (final ticket in tickets)
          _TicketRow(
            key: ValueKey('support-ticket-${ticket.id}'),
            ticket: ticket,
            onTap: () => unawaited(_open(ticket)),
          ),
      ],
    );
  }
}

/// "21:52" today, "21 Dec" before; the year only when it is not this year's.
String _messageWhen(DateTime at) {
  final local = at.toLocal();
  final now = ServerClock.now().toLocal();
  if (DateUtils.isSameDay(local, now)) return L10n.formatTime(local);
  return L10n.formatDate(
    local,
    local.year == now.year ? 'd MMM' : 'd MMM yyyy',
  );
}

/// "You: …", "Muhammad: …" or "Movera Support: …"; without the ride's lines
/// under the rider's own words. Null when there are none.
String? _lastWords(AppLocalizations l, SupportTicketMessage? last) {
  if (last == null || last.isJoinedLine) return null;
  final own = last.fromSupport ? null : SupportRideDetails.read(last.text);
  final words = (own?.words ?? supportBubbles(last, last.text).last)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (words.isEmpty) return null;
  if (!last.fromSupport) return l.supportYouWrote(words);
  final line = l.supportMoveraWrote(words);
  final person = last.isAi ? last.supportName : supportPerson(last);
  return person == null ? line : line.replaceFirst(l.supportMovera, person);
}

/// One conversation (approved picture chat-2-7): a white card with the
/// picture of who answers, what it is about, the last words, when, and the
/// status or the blue dot.
class _TicketRow extends StatelessWidget {
  const _TicketRow({super.key, required this.ticket, required this.onTap});

  final SupportTicketView ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final unread = ticket.unread;
    final last = _lastWords(l, ticket.lastMessage);
    // Beside large words the time and the status would leave them no room.
    final large = SupportLook.large(context);
    final title = Text(
      supportSubject(ticket.subject).title,
      style: SupportLook.text(
        46 / 3,
        weight: FontWeight.w700,
        letterSpacing: -.23,
        color: SupportLook.ink,
      ),
    );
    final words = Text(
      last ?? '',
      key: ValueKey('support-ticket-last-${ticket.id}'),
      maxLines: large ? 3 : 1,
      overflow: TextOverflow.ellipsis,
      style: SupportLook.text(
        13,
        height: 1.3,
        letterSpacing: -.1,
        weight: unread ? FontWeight.w500 : FontWeight.w400,
        color: unread ? SupportLook.ink : SupportLook.grey,
      ),
    );
    final when = switch (ticket.lastMessageAt) {
      final at? => Text(
        _messageWhen(at),
        key: ValueKey('support-ticket-when-${ticket.id}'),
        style: SupportLook.text(34 / 3, color: SupportLook.grey),
      ),
      null => const SizedBox.shrink(),
    };
    final state = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // New words in an open conversation: the dot says enough.
        if (!unread || ticket.isClosed)
          Flexible(
            child: Text(
              supportTicketStatus(l, ticket.status),
              style: SupportLook.text(35 / 3, color: SupportLook.grey),
            ),
          ),
        if (unread)
          Semantics(
            label: l.notificationUnread,
            child: Container(
              key: ValueKey('support-ticket-unread-${ticket.id}'),
              width: 26 / 3,
              height: 26 / 3,
              margin: EdgeInsets.only(left: ticket.isClosed ? 6 : 0),
              decoration: const BoxDecoration(
                color: Color(0xFF048BFF),
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 28 / 3),
          child: DecoratedBox(
            decoration: SupportLook.card(),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(SupportLook.round),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 40 / 3,
                    vertical: 38 / 3,
                  ),
                  child: Row(
                    children: [
                      SupportPicture(
                        size: 124 / 3,
                        name: supportPerson(ticket.lastMessage),
                        ai:
                            ticket.withAi ||
                            ticket.aiState == 'solved' ||
                            (ticket.lastMessage?.isAi ?? false),
                      ),
                      const SizedBox(width: 34 / 3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 8 / 3,
                          children: large
                              ? [
                                  title,
                                  if (last != null) words,
                                  Wrap(
                                    spacing: 10,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (ticket.lastMessageAt != null) when,
                                      state,
                                    ],
                                  ),
                                ]
                              : [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    spacing: 10,
                                    children: [
                                      Expanded(child: title),
                                      when,
                                    ],
                                  ),
                                  Row(
                                    spacing: 10,
                                    children: [
                                      Expanded(
                                        child: last == null
                                            ? const SizedBox.shrink()
                                            : words,
                                      ),
                                      state,
                                    ],
                                  ),
                                ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
