import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/support/application/support_ai.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/newest_message_scroll.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_chat_page.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/support/presentation/support_opening.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';
import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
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

/// The bubbles of [message]: the server puts the emergency number, the AI's
/// answer and its question in one message with empty lines between them, and
/// each stands alone (approved picture chat-2-4; the driver app does the
/// same).
List<String> supportBubbles(SupportTicketMessage message, String words) {
  if (message.auto != 'ai') return [words];
  final parts = [
    for (final part in words.split(RegExp(r'\n\s*\n')))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  return parts.isEmpty ? [words] : parts;
}

/// The first name of the person who wrote for Movera; null without one, and
/// for the AI. Never an e-mail.
String? supportPerson(SupportTicketMessage? message) {
  if (message?.isAi ?? false) return null;
  final name = message?.supportName?.trim() ?? '';
  return name.isEmpty || name.contains('@') ? null : name;
}

/// Who wrote it: the first name, or "Movera Support" without one.
String supportSenderLine(AppLocalizations l, SupportTicketMessage message) =>
    supportPerson(message) ?? l.supportMovera;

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

/// The clock under a bubble; null when the server named no time: none is
/// made up.
String? _clockOf(SupportTicketMessage message) =>
    message.at.year > 0 ? L10n.formatTime(message.at.toLocal()) : null;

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
        TickerProviderStateMixin {
  /// From the first message: his bubble, then the server's automatic answer.
  late final AnimationController? _story = widget.opening == null
      ? null
      : supportClock(this, 2.3);

  /// An answer that came while the rider looked, and its Yes and No.
  late final AnimationController _came = supportClock(this, .8)..value = .8;

  /// The messages before it; null: none came yet.
  int? _before;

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

  /// The AI writes its answer: nothing else tells the page in time.
  static const _readWriting = Duration(seconds: 3);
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
    _again?.cancel();
    final wait = (_shown?.aiWrites ?? false) ? _readWriting : _readAgain;
    _again = Timer(wait * (1 << _failures), () async {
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
    _came.dispose();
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

  /// Yes or No to the open question. His choice comes back as his message.
  Future<void> _choose(SupportQuestion question, bool yes) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _failed = null;
    });
    try {
      final next = await widget.repository.answer(
        widget.ticketId,
        question,
        yes: yes,
      );
      if (!mounted) return;
      _scroll.showNewest();
      setState(() {
        _show(next);
        _sending = false;
      });
    } on ApiError catch (error) {
      // Answered, or handed over, in the meantime: the chat as it is now.
      if (error.detail == SupportTicketRepository.notAsked &&
          await _readNow()) {
        if (mounted) setState(() => _sending = false);
        return;
      }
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
    final wrote = _shown;
    super._show(next);
    if ((wrote?.aiWrites ?? false) != next.aiWrites) {
      _failures = 0;
      if (_again != null) _waitToRead();
      if (wrote != null && next.messages.length > wrote.messages.length) {
        _before = wrote.messages.length;
        _came.forward(from: 0);
      }
    }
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

  String _aiName(SupportTicketView ticket) =>
      ticket.aiName ?? context.l10n.supportAiName;

  /// Who has joined, the newest one; null: Movera alone.
  String? _person(SupportTicketView? ticket) => ticket?.messages.reversed
      .where((message) => message.fromSupport || message.isJoinedLine)
      .map(supportPerson)
      .nonNulls
      .firstOrNull;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, page) {
      final ticket = _shown;
      return SupportChatPage(
        person: _person(ticket),
        ai: (ticket?.withAi ?? false) ? _aiName(ticket!) : null,
        writing: ticket?.aiWrites ?? false,
        // Owner 2026-11-02 "Can't write": solved and closed tickets take no
        // more messages; the rider opens a new one.
        foot: ticket == null
            ? null
            : ticket.isClosed
            // Smaller than the page: with the keyboard up it scrolls.
            ? _closed(
                context,
                ticket,
                page.maxHeight -
                    MediaQuery.viewInsetsOf(context).bottom -
                    SupportChatPage.over(context),
              )
            : _write(context),
        child: ticket == null
            ? _notRead(context)
            : _conversation(context, ticket),
      );
    },
  );

  Widget _notRead(BuildContext context) => PullEndRoom.middle(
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

  Widget _conversation(BuildContext context, SupportTicketView ticket) {
    final l = context.l10n;
    final begun = widget.opening;
    final (:ride, :first) = supportFirstMessage(ticket, _ride);
    final opening = ticket.spoken.firstOrNull;
    _scroll.opensAtEnd = begun != null || ticket.spoken.length > 1;
    var day = begun?.day;
    final messages = <Widget>[];
    for (final (i, message) in ticket.messages.indexed) {
      final own = message == opening && first != null;
      var words = own ? first : message.text;
      // His choice stands over it already.
      if (own && begun?.chosen != null) {
        words = '$words\n'.startsWith('${begun!.chosen}\n')
            ? words.substring(begun.chosen!.length).trim()
            : words;
      }
      if (own && words.isEmpty) continue;
      final at = message.at.toLocal();
      if (message.at.year > 0 && !DateUtils.isSameDay(day, at)) {
        messages.add(SupportDateLine(at));
        day = at;
      }
      if (message.isJoinedLine) {
        messages.add(
          SupportSystemPill(
            message.text,
            textKey: const ValueKey('support-joined-line'),
          ),
        );
        continue;
      }
      messages.add(
        // Not the list's own child: the same key on several children of a
        // list breaks it when a message comes.
        KeyedSubtree(
          child: _bubble(
            message,
            words,
            first: message == opening,
            before: i == 0 ? null : ticket.messages[i - 1],
            after: ticket.messages.elementAtOrNull(i + 1),
            // Its bubbles come up where the dots were.
            come: i >= (_before ?? ticket.messages.length),
          ),
        ),
      );
    }
    // SC-14: from the newest message, and it follows a new one.
    return SupportMessagesArea(
      controller: _scroll,
      children: [
        if (begun != null) ...begun.top else _card(ticket, ride),
        ...messages,
        if (ticket.isClosed)
          SupportSystemPill(
            supportTicketStatus(l, ticket.status),
            textKey: const ValueKey('support-ticket-status'),
          ),
        if (ticket.aiWrites) SupportAiWriting(name: _aiName(ticket)),
        if (ticket.question case final question?) _yesNo(l, question),
      ],
    );
  }

  Widget _yesNo(AppLocalizations l, SupportQuestion question) => SupportPop(
    clock: _came,
    at: .3,
    child: Padding(
      padding: const EdgeInsets.only(top: 22 / 3 - SupportChoicePill.touch),
      child: Wrap(
        spacing: 22 / 3,
        children: [
          for (final (name, label, yes) in [
            ('yes', l.rcYes, true),
            ('no', l.rcNo, false),
          ])
            MergeSemantics(
              key: ValueKey('support-answer-$name'),
              child: Semantics(
                button: true,
                enabled: !_sending,
                child: InkWell(
                  onTap: _sending
                      ? null
                      : () => unawaited(_choose(question, yes)),
                  customBorder: const StadiumBorder(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: SupportChoicePill.touch,
                    ),
                    child: SupportChoicePill(label: label),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _card(SupportTicketView ticket, SupportRideDetails? ride) {
    final subject = supportSubject(ticket.subject);
    return SupportRideCard(
      ride: ride,
      line: subject.below,
      topic: subject.title.isEmpty ? null : subject.title,
    );
  }

  /// Whether [next] is the same person's, in the same minute: the time then
  /// stands under the last one only.
  bool _goesOn(SupportTicketMessage? message, SupportTicketMessage? next) =>
      message != null &&
      next != null &&
      message.fromSupport &&
      next.fromSupport &&
      !message.isJoinedLine &&
      !next.isJoinedLine &&
      message.at.year > 0 &&
      message.isAi == next.isAi &&
      supportPerson(message) == supportPerson(next) &&
      DateUtils.isSameDay(message.at.toLocal(), next.at.toLocal()) &&
      _clockOf(message) == _clockOf(next);

  Widget _bubble(
    SupportTicketMessage message,
    String text, {
    required bool first,
    required SupportTicketMessage? before,
    required SupportTicketMessage? after,
    required bool come,
  }) {
    final parts = supportBubbles(message, text);
    final bubbles = [
      for (final (i, part) in parts.indexed)
        SupportBubble(
          key: ValueKey(
            'support-ticket-message-${message.from}${i == 0 ? '' : '-$i'}',
          ),
          text: part,
          mine: !message.fromSupport,
          sent: !message.fromSupport,
          near: i > 0 || _goesOn(before, message),
          // Only the time: the names stand in the top bar and in each line
          // that says who has joined.
          below: i + 1 < parts.length || _goesOn(message, after)
              ? null
              : _clockOf(message),
        ),
    ];
    final bubble = bubbles.length == 1
        ? bubbles.single
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: bubbles,
          );
    if (come && message.fromSupport) {
      return Semantics(
        container: true,
        liveRegion: true,
        child: SupportPop(clock: _came, at: 0, child: bubble),
      );
    }
    if (message.auto == 'person_wrote') {
      return SupportWritten(
        clock: _story,
        dotsAt: .75,
        bubbleAt: 1.83,
        bubble: bubble,
      );
    }
    return first && !message.fromSupport
        ? SupportPop(
            clock: _story,
            at: 0,
            origin: Alignment.bottomRight,
            child: bubble,
          )
        : bubble;
  }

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
        boxShadow: [SupportLook.barShadow],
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
                Text(
                  // A line for each sentence, as in the approved picture.
                  l.supportTicketClosedNote.replaceFirst('. ', '.\n'),
                  textAlign: TextAlign.center,
                  style: SupportLook.text(
                    13,
                    height: 54 / 39,
                    color: SupportLook.grey,
                  ),
                ),
                const SizedBox(height: 38 / 3),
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
              if (_failed case final failed?) ...[
                const SizedBox(height: 8),
                SupportErrorLine(failed),
              ],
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
                SupportWideButton(
                  key: const ValueKey('support-ticket-new'),
                  label: l.supportNewTicket,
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

  Widget _write(BuildContext context) => SupportWriteBar(
    error: switch (_failed) {
      final failed? => SupportErrorLine(failed),
      null => null,
    },
    field: ValueListenableBuilder(
      valueListenable: _reply,
      builder: (context, words, _) => SupportWriteField(
        fieldKey: const ValueKey('support-ticket-reply'),
        sendKey: const ValueKey('support-ticket-reply-send'),
        controller: _reply,
        hint: context.l10n.supportReplyHint,
        sendLabel: context.l10n.supportReplySend,
        sending: _sending,
        maxLength: 5000,
        empty: words.text.trim().isEmpty,
        onSend: _sending ? null : _send,
      ),
    ),
  );
}
