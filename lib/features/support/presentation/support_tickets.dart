import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

/// Contract v0.9.0 (owner, 2026-10-27): the rider's support tickets and
/// Movera's answers, read from movera-server.
class SupportTicketList extends StatefulWidget {
  const SupportTicketList({super.key, this.repository});

  final SupportTicketRepository? repository;

  @override
  State<SupportTicketList> createState() => _SupportTicketListState();
}

/// v0.10.4: the contract word for the ticket status (statusWords
/// ticketStatus); an unknown code reads as open. Owner 2026-12-25 "keep only
/// Fermé": `resolved` reads "Closed" too.
String supportTicketStatus(AppLocalizations l, String status) =>
    statusWord(l, 'ticketStatus', status == 'resolved' ? 'closed' : status) ??
    l.swTicketStatusOpen;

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

/// "21 Dec · 21:52" on this phone's clock; the year only when it is not this
/// year's.
String _messageWhen(DateTime at) {
  final local = at.toLocal();
  final thisYear = local.year == ServerClock.now().year;
  final day = L10n.formatDate(local, thisYear ? 'd MMM' : 'd MMM yyyy');
  return '$day · ${L10n.formatTime(local)}';
}

/// "You: …" or "Movera Support: …"; without the ride's lines under the
/// rider's own words. Null when there are none.
String? _lastWords(AppLocalizations l, SupportTicketMessage? last) {
  if (last == null || last.isJoinedLine) return null;
  final own = last.fromSupport ? null : SupportRideDetails.read(last.text);
  final words = (own?.words ?? last.text)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (words.isEmpty) return null;
  return last.fromSupport
      ? l.supportMoveraWrote(words)
      : l.supportYouWrote(words);
}

/// A white row as on Help (approved picture support-messages-1): what it is
/// about, the ride and the last words under it, the status, the last
/// message's date and time, and the arrow.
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
    final when = switch (ticket.lastMessageAt) {
      final at? => Text(
        _messageWhen(at),
        key: ValueKey('support-ticket-when-${ticket.id}'),
        textAlign: TextAlign.end,
        style: SupportLook.text(12, color: SupportLook.muted),
      ),
      null => null,
    };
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
        if (_lastWords(l, ticket.lastMessage) case final last?) ...[
          const SizedBox(height: 2),
          Text(
            last,
            key: ValueKey('support-ticket-last-${ticket.id}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: SupportLook.text(13, height: 1.3),
          ),
        ],
        if (large) ...[status, ?when],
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [status, ?when],
              ),
            ),
            const SizedBox(width: 8),
          ],
          const RiderChevron(),
        ],
      ),
    );
  }
}

/// Who wrote it (approved picture admin-support-chat-5): the first name, or
/// "Movera Support" without one; never an e-mail.
String supportSenderLine(AppLocalizations l, SupportTicketMessage message) {
  final name = message.supportName?.trim();
  return name == null || name.isEmpty || name.contains('@')
      ? l.supportMovera
      : name;
}

/// Under a bubble: "Muhammad · 22:10", and the time alone under the rider's
/// own. Null when there is nothing to say.
String? _underMessage(AppLocalizations l, SupportTicketMessage message) {
  final line = [
    if (message.fromSupport) supportSenderLine(l, message),
    // The server named no time: none is made up.
    if (message.at.year > 0) L10n.formatTime(message.at.toLocal()),
  ].join(' · ');
  return line.isEmpty ? null : line;
}

/// Opens the ticket the server just made (owner 2026-12-25). The pages the
/// message was written on go: back from the conversation is Help, or the page
/// the rider began on.
void openSupportConversation(
  BuildContext context,
  SupportTicketView ticket, {
  required SupportTicketRepository repository,
  SupportRide? ride,
  SupportOpening? opening,
}) {
  final sent = ModalRoute.of(context);
  unawaited(
    Navigator.of(context).pushAndRemoveUntil(
      RightToLeftTransition<void>(
        SupportTicketThread(
          ticketId: ticket.id,
          repository: repository,
          opened: ticket,
          // The same message within a minute opens the ticket made first:
          // its own ride counts.
          ride: SupportController.tripIdOf(ride) == ticket.tripId ? ride : null,
          opening: opening,
        ),
        inPlace: opening != null,
        // Named as a push names it, so a push for this ticket finds it open.
        settings: RouteSettings(
          name: AppRoutes.supportTicket,
          arguments: ticket.id,
        ),
      ),
      (route) =>
          route != sent && route.settings.arguments != supportStep.arguments,
    ),
  );
}

/// One ticket as a chat (owner QO-1): Movera's answers and the rider's
/// messages, and a box to write again while the ticket is not closed.
class SupportTicketThread extends StatefulWidget {
  const SupportTicketThread({
    super.key,
    required this.ticketId,
    required this.repository,
    this.opened,
    this.ride,
    this.opening,
  });

  /// The page this conversation began on: it goes on here.
  final SupportOpening? opening;

  /// The ticket as the server answered when it was made: shown at once, and
  /// also when it cannot be read again.
  final SupportTicketView? opened;

  /// The ride it is about, when the rider just chose it.
  final SupportRide? ride;

  final String ticketId;
  final SupportTicketRepository repository;

  @override
  State<SupportTicketThread> createState() => _SupportTicketThreadState();
}

class _SupportTicketThreadState extends State<SupportTicketThread>
    with
        _SupportRead<SupportTicketThread, SupportTicketView>,
        SingleTickerProviderStateMixin {
  /// From the first message: his bubble, then the server's automatic answer.
  late final AnimationController? _story = widget.opening == null
      ? null
      : supportClock(this, 2.3);

  @override
  Future<SupportTicketView> _fetch() => widget.repository.one(widget.ticketId);

  @override
  bool _concerns(String ticketId) => ticketId == widget.ticketId;

  final _reply = TextEditingController();

  /// The comment beside the stars; what he had not sent stays in [_reply].
  final _comment = TextEditingController();
  final _scroll = NewestMessageScroll();
  bool _sending = false;

  /// "Solve without a message" sends no push, nor does opening it again: the
  /// conversation in front is read again quietly, closed or not, so the page
  /// closes and opens as support does it.
  static const _readAgain = Duration(seconds: 20);
  Timer? _again;

  /// Failed one after another: the page then waits longer, up to 160 s.
  int _failures = 0;

  /// The ride the ticket is about, when the app can read it.
  late SupportRide? _ride = widget.ride;
  late bool _lookedForRide = widget.ride?.reservation != null;

  @override
  void initState() {
    super.initState();
    if (widget.opened case final opened?) _show(opened);
    _story?.forward();
    _reply.addListener(_keepDraft);
    _comment.addListener(_keepComment);
    unawaited(_readDraft());
    _waitToRead();
  }

  void _waitToRead() {
    _again = Timer(_readAgain * (1 << _failures), () async {
      final state = WidgetsBinding.instance.lifecycleState;
      // Reading a ticket also marks it read: only while it is looked at.
      if (_shown != null &&
          !_sending &&
          (state == null || state == AppLifecycleState.resumed) &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        final answered = await _readNow();
        _failures = answered ? 0 : (_failures + 1).clamp(0, 3);
      }
      if (mounted) _waitToRead();
    });
  }

  /// SC-9: the reply box's words are kept on the phone for this ticket;
  /// put back only when nothing was typed yet.
  bool _draftRead = false;
  late final String _draftChat = SupportDraft.ticketChat(widget.ticketId);
  late final String _commentChat = SupportDraft.ratingChat(widget.ticketId);

  Future<void> _readDraft() async {
    final kept = _reply.text.isEmpty ? await SupportDraft.read(_draftChat) : '';
    final comment = await SupportDraft.read(_commentChat);
    if (!mounted) return;
    _draftRead = true;
    if (_comment.text.isEmpty) _comment.text = comment;
    if (kept.isNotEmpty && _reply.text.isEmpty) {
      _reply.text = kept;
      // Closed while he was away: the words can go to a new ticket.
      if (_shown?.isClosed ?? false) {
        setState(() => _closedWhileWriting = true);
      }
    } else {
      _keepDraft();
    }
  }

  /// After sending the box is empty, so the kept words go too.
  void _keepDraft() {
    if (_draftRead) unawaited(SupportDraft.write(_draftChat, _reply.text));
  }

  void _keepComment() {
    if (_draftRead) unawaited(SupportDraft.write(_commentChat, _comment.text));
  }

  /// SC-13: the ticket did not load; read it again.
  void _retry() {
    setState(() => _failedToLoad = false);
    unawaited(_read());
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
    _story?.dispose();
    _reply
      ..removeListener(_keepDraft)
      ..dispose();
    _comment
      ..removeListener(_keepComment)
      ..dispose();
    _scroll.dispose();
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
      _scroll.showNewest();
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
      // Open again: the comment box goes, so its words become his reply.
      if ((_shown?.isClosed ?? false) && _reply.text.isEmpty) {
        _reply.text = _comment.text;
        _comment.clear();
      }
    } else if (_shown?.isClosed != true && _reply.text.trim().isNotEmpty) {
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
        text: _comment.text,
      );
      if (!mounted) return;
      _comment.clear();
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
    title: widget.opening?.title ?? context.l10n.supportMessages,
    backLabel: context.l10n.back,
    onBack: () => Navigator.maybePop(context),
    child: LayoutBuilder(
      builder: (context, page) {
        final ticket = _shown;
        if (ticket == null) {
          return PullEndRoom.middle(
            child: _failedToLoad
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    // SC-13: Try again, as the ticket list has it.
                    child: Column(
                      key: const ValueKey('support-ticket-error'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          context.l10n.supportTicketsFailed,
                          textAlign: TextAlign.center,
                          style: SupportLook.text(15),
                        ),
                        RiderTextLink(context.l10n.retry, onPressed: _retry),
                      ],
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
    final opening = ticket.spoken.firstOrNull;
    _scroll.opensAtEnd = ticket.spoken.length > 1;
    // SC-14: from the newest message, and it follows a new one.
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        SupportLook.side,
        RiderFixedTopPage.over(context) + (widget.opening == null ? 18 : 16),
        SupportLook.side,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.opening case final begun?)
            begun.top
          else ...[
            SupportRideCard(
              title: subject.title,
              below: subject.below,
              status: supportTicketStatus(l, ticket.status),
              ride: ride,
            ),
            const SizedBox(height: 18),
          ],
          for (final message in ticket.messages)
            if (message.isJoinedLine)
              SupportJoinedLine(text: message.text, name: message.supportName)
            else if (message != opening || first == null || first.isNotEmpty)
              // Not on the list's own child: the same key on several children
              // of a list breaks it when a message comes.
              Align(
                alignment: message.fromSupport
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: _bubble(
                  l,
                  message,
                  first: message == opening,
                  text: message == opening
                      ? first ?? message.text
                      : message.text,
                ),
              ),
        ],
      ),
    );
  }

  Widget _bubble(
    AppLocalizations l,
    SupportTicketMessage message, {
    required bool first,
    required String text,
  }) {
    final key = ValueKey('support-ticket-message-${message.from}');
    if (widget.opening == null) {
      return SupportBubble(
        key: key,
        text: text,
        mine: !message.fromSupport,
        below: _underMessage(l, message),
      );
    }
    final greeting = message.auto == 'person_wrote';
    if (message.fromSupport) {
      return SupportMoveraRow(
        bubbleKey: key,
        text: text,
        below: greeting ? null : _underMessage(l, message),
        clock: greeting ? _story : null,
        pictureAt: .65,
        dotsAt: .75,
        bubbleAt: 1.83,
      );
    }
    return SupportPop(
      clock: first ? _story : null,
      at: 0,
      origin: Alignment.bottomRight,
      child: SupportBubble(
        key: key,
        text: text,
        below: first ? null : _underMessage(l, message),
        opening: true,
      ),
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
                  comment: _comment,
                  sending: _sending,
                  onSend: _rate,
                ),
              if (_failed case final failed?) _error(failed),
              if (_closedWhileWriting) ...[
                const SizedBox(height: 12),
                Text(
                  _reply.text.trim(),
                  key: const ValueKey('support-ticket-unsent'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: SupportLook.text(14.5, height: 1.35),
                ),
                const SizedBox(height: 8),
                RiderRoundButton(
                  key: const ValueKey('support-ticket-new'),
                  label: l.supportNewTicket,
                  kind: RiderButtonKind.grey,
                  height: 47,
                  fontSize: 14.5,
                  onPressed: () {
                    final words = _reply.text;
                    // They go along to the new ticket.
                    unawaited(SupportDraft.write(_draftChat, ''));
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        settings: supportStep,
                        builder: (_) => SupportChat(initialText: words),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _write(BuildContext context) {
    final begun = widget.opening;
    return SafeArea(
      top: false,
      child: Padding(
        padding: begun == null
            ? const EdgeInsets.fromLTRB(
                SupportLook.side,
                6,
                SupportLook.side,
                12,
              )
            : const EdgeInsets.fromLTRB(
                SupportLook.side,
                8,
                SupportLook.side,
                16,
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failed case final failed?) _error(failed),
            ValueListenableBuilder(
              valueListenable: _reply,
              builder: (context, words, _) => SupportWriteField(
                fieldKey: const ValueKey('support-ticket-reply'),
                sendKey: const ValueKey('support-ticket-reply-send'),
                controller: _reply,
                hint: begun?.hint ?? context.l10n.supportReplyHint,
                sendLabel: context.l10n.supportReplySend,
                sending: _sending,
                maxLength: 5000,
                // The page it goes on from has a grey button without words.
                closedLook: begun != null,
                onSend: _sending || (begun != null && words.text.trim().isEmpty)
                    ? null
                    : _send,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
