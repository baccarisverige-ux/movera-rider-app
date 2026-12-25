import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// Contract v0.9.0 (owner, 2026-10-27): the rider's support tickets and
/// Movera's answers, read from movera-server.
class SupportTicketList extends StatefulWidget {
  const SupportTicketList({super.key, this.repository});

  final SupportTicketRepository? repository;

  @override
  State<SupportTicketList> createState() => _SupportTicketListState();
}

/// v0.10.4: the contract word for the ticket status (statusWords
/// ticketStatus); an unknown code reads as open. Job 19: `resolved` reads
/// "Solved", as in the approved picture.
String supportTicketStatus(AppLocalizations l, String status) =>
    status == 'resolved'
    ? l.supportStatusSolved
    : statusWord(l, 'ticketStatus', status) ?? l.swTicketStatusOpen;

/// Job 19, N6: reads the server when the page opens, when Movera answers (a
/// push) and when the rider comes back to the app. What is shown stays until
/// the new answer is here, and stays when a read fails.
mixin _SupportRead<W extends StatefulWidget, T> on State<W> {
  T? _shown;
  bool _failedToLoad = false;
  int _reads = 0;
  StreamSubscription<String>? _answers;
  late final AppLifecycleListener _lifecycle;

  Future<T> _fetch();

  /// Whether an answer on [ticketId] changes this page.
  bool _concerns(String ticketId) => true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_read()));
    _answers = SupportUpdates.answered.listen((ticketId) {
      if (_concerns(ticketId)) unawaited(_read());
    });
    unawaited(_read());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_answers?.cancel());
    super.dispose();
  }

  Future<void> _read() => _readNow();

  /// Whether the server answered.
  Future<bool> _readNow() async {
    final read = ++_reads;
    try {
      final next = await _fetch();
      if (mounted && read == _reads) setState(() => _show(next));
      return true;
    } catch (_) {
      if (mounted && read == _reads && _shown == null) {
        setState(() => _failedToLoad = true);
      }
      return false;
    }
  }

  /// Shows [next]; a read that started earlier no longer counts.
  void _show(T next) {
    _reads++;
    _shown = next;
    _failedToLoad = false;
  }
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

/// A white row as on Help (approved picture support-messages-1): what it is
/// about, the ride under it, the status and the arrow.
class _TicketRow extends StatelessWidget {
  const _TicketRow({super.key, required this.ticket, required this.onTap});

  final SupportTicketView ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final subject = supportSubject(ticket.subject);
    final status = Text(
      supportTicketStatus(l, ticket.status),
      style: SupportLook.text(13, color: SupportLook.muted),
    );
    // Beside large words the status would leave them no room.
    final large = SupportLook.large(context);
    return RiderLineRow(
      icon: supportTopicIcon(ticket.category),
      // The page has its own sides.
      side: 0,
      onTap: onTap,
      words: [
        RiderWholeWords(
          subject.title,
          style: RiderLineRow.titleStyleOf(FontWeight.w500),
        ),
        if (subject.below case final below?) ...[
          const SizedBox(height: 2),
          Text(below, style: SupportLook.text(13, color: SupportLook.muted)),
        ],
        if (large) status,
      ],
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ticket.unread)
            Semantics(
              label: l.notificationUnread,
              child: Container(
                key: ValueKey('support-ticket-unread-${ticket.id}'),
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 6),
                decoration: const BoxDecoration(
                  color: Color(0xFFE5484D),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          if (!large) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 90),
              child: status,
            ),
            const SizedBox(width: 8),
          ],
          const RiderChevron(),
        ],
      ),
    );
  }
}

/// v0.18.15 (owner QO-2 "Agent first name"): "`<first name>` · Movera
/// Support", or "Movera Support" without a name; never an e-mail.
String supportSenderLine(AppLocalizations l, SupportTicketMessage message) {
  final name = message.supportName?.trim();
  return name == null || name.isEmpty || name.contains('@')
      ? l.supportMovera
      : l.supportAgentLine(name);
}

/// One ticket as a chat (owner QO-1): Movera's answers and the rider's
/// messages, and a box to write again while the ticket is not closed.
class SupportTicketThread extends StatefulWidget {
  const SupportTicketThread({
    super.key,
    required this.ticketId,
    required this.repository,
  });

  final String ticketId;
  final SupportTicketRepository repository;

  @override
  State<SupportTicketThread> createState() => _SupportTicketThreadState();
}

class _SupportTicketThreadState extends State<SupportTicketThread>
    with _SupportRead<SupportTicketThread, SupportTicketView> {
  @override
  Future<SupportTicketView> _fetch() => widget.repository.one(widget.ticketId);

  @override
  bool _concerns(String ticketId) => ticketId == widget.ticketId;

  final _reply = TextEditingController();
  bool _sending = false;

  /// "Solve without a message" sends no push: an open conversation in front
  /// is read again quietly, so the page closes when support closes it.
  static const _readAgain = Duration(seconds: 20);
  Timer? _again;

  /// The ride the ticket is about, when the app can read it.
  SupportRide? _ride;
  bool _lookedForRide = false;

  @override
  void initState() {
    super.initState();
    _again = Timer.periodic(_readAgain, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (_shown?.isClosed == false &&
          !_sending &&
          (state == null || state == AppLifecycleState.resumed) &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        unawaited(_read());
      }
    });
  }

  /// Once: the ride the app knows; read from the server only when the
  /// message does not tell it. A blocked rider has no list of rides.
  Future<void> _findRide(SupportTicketView ticket) async {
    final trip = ticket.tripId;
    if (_lookedForRide || trip == null || trip.isEmpty) return;
    _lookedForRide = true;
    final support = AppScope.instance.support;
    _ride = support.knownRide(trip);
    if (_ride != null ||
        RiderModeration.noRideChanges ||
        supportFirstMessage(ticket, null).ride != null) {
      return;
    }
    final found = await support.findRide(trip);
    if (found != null && mounted) setState(() => _ride = found);
  }

  /// Why the last try failed; null: it did not.
  String? _failed;

  @override
  void dispose() {
    _again?.cancel();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _failed = null;
    });
    try {
      final next = await widget.repository.write(widget.ticketId, text);
      if (!mounted) return;
      _reply.clear();
      setState(() {
        _show(next);
        _sending = false;
      });
    } on ApiError catch (error) {
      await _refused(error);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _failed = _why(null);
      });
    }
  }

  /// Job 19, N8: Movera closed the ticket while the rider wrote. The page
  /// shows the closed text; the words stay and go along to a new ticket.
  Future<void> _refused(ApiError error) async {
    final status = switch (error.detail) {
      'ticket_closed' => 'closed',
      'ticket_solved' => 'resolved',
      _ => null,
    };
    if (status != null) await _read();
    if (!mounted) return;
    setState(() {
      _sending = false;
      _failed = status == null ? _why(error) : null;
      final shown = _shown;
      if (status != null && shown != null && !shown.isClosed) {
        _show(shown.withStatus(status));
      }
    });
  }

  String _why(Object? error) =>
      (error == null ? null : supportLimitText(L10n.current, error)) ??
      L10n.current.supportReplyFailed;

  /// Movera closed the ticket while the rider wrote: their words can go to
  /// a new ticket.
  bool _closedWhileWriting = false;

  @override
  void _show(SupportTicketView next) {
    if (!next.isClosed) {
      _closedWhileWriting = false;
    } else if (_shown?.isClosed == false && _reply.text.trim().isNotEmpty) {
      _closedWhileWriting = true;
    }
    super._show(next);
    unawaited(_findRide(next));
  }

  /// 0: not chosen yet.
  int _stars = 0;

  /// v0.18.231: stars and an optional comment, once.
  Future<void> _rate() async {
    if (_stars == 0 || _sending) return;
    setState(() {
      _sending = true;
      _failed = null;
    });
    String? failed;
    try {
      final next = await widget.repository.rate(
        widget.ticketId,
        stars: _stars,
        text: _reply.text,
      );
      if (!mounted) return;
      _reply.clear();
      _closedWhileWriting = false;
      _show(next);
    } on ApiError catch (error) {
      failed = switch (error.detail) {
        // Given before, or support opened the chat again: show it as it is.
        'feedback_given' ||
        'ticket_not_solved' => await _readNow() ? null : _why(null),
        _ => _why(error),
      };
    } catch (_) {
      failed = _why(null);
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) => RiderFixedTopPage(
    title: context.l10n.supportMessages,
    backLabel: context.l10n.back,
    onBack: () => Navigator.maybePop(context),
    child: LayoutBuilder(
      builder: (context, page) {
        final ticket = _shown;
        if (ticket == null) {
          return Center(
            child: _failedToLoad
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.l10n.supportTicketsFailed,
                      textAlign: TextAlign.center,
                      style: SupportLook.text(15),
                    ),
                  )
                : const CircularProgressIndicator(),
          );
        }
        return Column(
          children: [
            Expanded(child: _conversation(context, ticket)),
            // Owner 2026-11-02 "Can't write": solved and closed tickets take
            // no more messages; the rider opens a new one.
            if (ticket.isClosed)
              _closed(
                context,
                ticket,
                // Smaller than the page: with the keyboard up it scrolls.
                page.maxHeight - RiderFixedTopPage.over(context),
              )
            else
              _write(context),
          ],
        );
      },
    ),
  );

  Widget _conversation(BuildContext context, SupportTicketView ticket) {
    final l = context.l10n;
    final subject = supportSubject(ticket.subject);
    final (:ride, :first) = supportFirstMessage(ticket, _ride);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        SupportLook.side,
        RiderFixedTopPage.over(context) + 18,
        SupportLook.side,
        8,
      ),
      children: [
        SupportRideCard(
          title: subject.title,
          below: subject.below,
          status: supportTicketStatus(l, ticket.status),
          ride: ride,
        ),
        const SizedBox(height: 18),
        for (final (i, message) in ticket.messages.indexed)
          if (i > 0 || first == null || first.isNotEmpty)
            // Not on the list's own child: the same key on several children
            // of a list breaks it when a message comes.
            Align(
              alignment: message.fromSupport
                  ? Alignment.centerLeft
                  : Alignment.centerRight,
              child: SupportBubble(
                key: ValueKey('support-ticket-message-${message.from}'),
                text: i == 0 ? first ?? message.text : message.text,
                sender: message.fromSupport
                    ? supportSenderLine(l, message)
                    : null,
              ),
            ),
      ],
    );
  }

  Widget _error(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: Text(
      text,
      style: SupportLook.text(13, color: const Color(0xFFB42318)),
    ),
  );

  Widget _closed(
    BuildContext context,
    SupportTicketView ticket,
    double height,
  ) {
    final l = context.l10n;
    return Container(
      key: const ValueKey('support-ticket-closed'),
      constraints: BoxConstraints(maxHeight: height > 0 ? height : 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: RiderLook.line)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          SupportLook.side,
          14,
          SupportLook.side,
          16,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!ticket.saysFinished) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: RiderLook.card,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    l.supportTicketClosedNote,
                    style: SupportLook.text(
                      13.3,
                      height: 1.35,
                      color: RiderTripLook.cardWords,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (ticket.feedback case final given?)
                Text(
                  given.isEmpty
                      ? l.supportRatingThanks
                      : l.supportCommentThanks,
                  key: const ValueKey('support-ticket-comment-done'),
                  textAlign: TextAlign.center,
                  style: SupportLook.text(15, height: 1.35),
                )
              else
                SupportRating(
                  stars: _stars,
                  onStars: (stars) => setState(() => _stars = stars),
                  comment: _reply,
                  sending: _sending,
                  onSend: _rate,
                ),
              if (_failed case final failed?) _error(failed),
              if (_closedWhileWriting) ...[
                const SizedBox(height: 8),
                RiderRoundButton(
                  key: const ValueKey('support-ticket-new'),
                  label: l.supportNewTicket,
                  kind: RiderButtonKind.grey,
                  height: 47,
                  fontSize: 14.5,
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => SupportChat(initialText: _reply.text),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _write(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        SupportLook.side,
        6,
        SupportLook.side,
        12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failed case final failed?) _error(failed),
          SupportWriteField(
            fieldKey: const ValueKey('support-ticket-reply'),
            sendKey: const ValueKey('support-ticket-reply-send'),
            controller: _reply,
            hint: context.l10n.supportReplyHint,
            sendLabel: context.l10n.supportReplySend,
            sending: _sending,
            maxLength: 5000,
            onSend: _sending ? null : _send,
          ),
        ],
      ),
    ),
  );
}
