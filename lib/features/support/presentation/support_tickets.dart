import 'dart:async';

import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/status_words.g.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/application/support_updates.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/l10n/l10n.dart';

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
          Card(
            elevation: 0,
            color: const Color(0xFFF4F6F8),
            child: ListTile(
              key: ValueKey('support-ticket-${ticket.id}'),
              title: Text(
                ticket.subject,
                style: moveraFont(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(supportTicketStatus(l, ticket.status)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ticket.unread)
                    Semantics(
                      label: l.notificationUnread,
                      child: Container(
                        key: ValueKey('support-ticket-unread-${ticket.id}'),
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: const BoxDecoration(
                          color: Color(0xFFE5484D),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: () => unawaited(_open(ticket)),
            ),
          ),
      ],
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

const _dark = Color(0xFF0B2A3C);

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

  /// Why the last try failed; null: it did not.
  String? _failed;

  /// SC-9: the reply box's words are kept on the phone for this ticket;
  /// put back only when nothing was typed yet.
  bool _draftRead = false;
  String get _draftChat => SupportDraft.ticketChat(widget.ticketId);

  @override
  void initState() {
    super.initState();
    _reply.addListener(_keepDraft);
    unawaited(_readDraft());
  }

  Future<void> _readDraft() async {
    final kept = _reply.text.isEmpty ? await SupportDraft.read(_draftChat) : '';
    if (!mounted) return;
    _draftRead = true;
    if (kept.isNotEmpty && _reply.text.isEmpty) {
      _reply.text = kept;
    } else {
      _keepDraft();
    }
  }

  /// After sending the box is empty, so the kept words go too.
  void _keepDraft() {
    if (_draftRead) unawaited(SupportDraft.write(_draftChat, _reply.text));
  }

  /// SC-13: the ticket did not load; read it again.
  void _retry() {
    setState(() => _failedToLoad = false);
    unawaited(_read());
  }

  @override
  void dispose() {
    _reply
      ..removeListener(_keepDraft)
      ..dispose();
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
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        // The approved picture is white; Flutter tints a scrolled bar.
        backgroundColor: Colors.white,
        scrolledUnderElevation: 0,
        title: Text(
          l.supportMessages,
          style: moveraFont(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _dark,
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, page) {
          final ticket = _shown;
          if (ticket == null) {
            return Center(
              // SC-13: Try again, as the ticket list has it.
              child: _failedToLoad
                  ? Column(
                      key: const ValueKey('support-ticket-error'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l.supportTicketsFailed),
                        TextButton(onPressed: _retry, child: Text(l.retry)),
                      ],
                    )
                  : const CircularProgressIndicator(),
            );
          }
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      ticket.subject,
                      style: moveraFont(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: _dark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      supportTicketStatus(l, ticket.status),
                      style: moveraFont(fontSize: 14, color: _dark),
                    ),
                    const SizedBox(height: 16),
                    for (final message in ticket.messages)
                      Align(
                        alignment: message.fromSupport
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        // Not on the list's own child: the same key on several
                        // children of a list breaks it when a message comes.
                        child: Container(
                          key: ValueKey(
                            'support-ticket-message-${message.from}',
                          ),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          constraints: const BoxConstraints(maxWidth: 300),
                          decoration: BoxDecoration(
                            color: message.fromSupport
                                ? const Color(0xFFEFF5F9)
                                : _dark,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (message.fromSupport)
                                Text(
                                  supportSenderLine(l, message),
                                  style: moveraFont(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _dark,
                                  ),
                                ),
                              Text(
                                message.text,
                                style: moveraFont(
                                  fontSize: 14,
                                  color: message.fromSupport
                                      ? _dark
                                      : Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Owner 2026-11-02 "Can't write": solved and closed tickets take
              // no more messages; the rider opens a new one.
              if (ticket.isClosed)
                Container(
                  key: const ValueKey('support-ticket-closed'),
                  // Smaller than the page: with the keyboard up it scrolls.
                  constraints: BoxConstraints(maxHeight: page.maxHeight),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFFE5E9EC))),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!ticket.saysFinished) ...[
                            Text(l.supportTicketClosedNote),
                            const SizedBox(height: 8),
                          ],
                          if (ticket.feedback case final given?)
                            Text(
                              given.isEmpty
                                  ? l.supportRatingThanks
                                  : l.supportCommentThanks,
                              key: const ValueKey(
                                'support-ticket-comment-done',
                              ),
                            )
                          else
                            SupportRating(
                              stars: _stars,
                              onStars: (stars) =>
                                  setState(() => _stars = stars),
                              comment: _reply,
                              sending: _sending,
                              onSend: _rate,
                            ),
                          if (_failed != null)
                            Text(
                              _failed!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          if (_closedWhileWriting) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              key: const ValueKey('support-ticket-new'),
                              onPressed: () =>
                                  Navigator.of(context).pushReplacement(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          SupportChat(initialText: _reply.text),
                                    ),
                                  ),
                              child: Text(l.supportNewTicket),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_failed != null)
                          Text(
                            _failed!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                keyboardAppearance: MoveraKeyboard.appearance,
                                autocorrect: MoveraKeyboard.autocorrect,
                                enableSuggestions:
                                    MoveraKeyboard.enableSuggestions,
                                textInputAction: MoveraKeyboard.action,
                                key: const ValueKey('support-ticket-reply'),
                                controller: _reply,
                                maxLength: 5000,
                                minLines: 1,
                                maxLines: 4,
                                decoration: InputDecoration(
                                  hintText: l.supportReplyHint,
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              key: const ValueKey('support-ticket-reply-send'),
                              style: FilledButton.styleFrom(
                                backgroundColor: _dark,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _sending ? null : _send,
                              child: Text(l.supportReplySend),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
