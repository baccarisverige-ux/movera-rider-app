part of 'support.dart';

/// Sends a rider's message about a ride to Movera (`POST
/// /rides/{id}/disputes`, the same review queue as "Report an issue" on the
/// receipt).
typedef SupportMessageSender =
    Future<dynamic> Function({
      required String rideId,
      required String reason,
      String? detail,
    });

/// Sends a help request that is not about one ride.
typedef SupportHelpSender = Future<dynamic> Function({required String text});

/// v0.18.15: opens a ticket on an admin topic (tests replace it).
typedef SupportTopicSender =
    Future<dynamic> Function({
      String? tripId,
      required String category,
      required String text,
    });

/// UI-03: the in-app way to reach Movera about a ride. It used to be a
/// chat whose input read "Support messaging unavailable" — a dead end for a
/// rider with a money problem when the build has no support email. Now a
/// ride issue is a short message form sent to Movera's review queue; with no
/// ride picked it points to the ride list (and to email when configured).
class SupportChat extends StatefulWidget {
  const SupportChat({
    super.key,
    this.ride,
    this.issue,
    this.topic,
    this.contact,
    this.send,
    this.sendHelp,
    this.sendTopic,
    this.initialText = '',
    this.onOver,
  }) : receipt = null;

  /// "Report an issue with this receipt" (owner 2026-12-25 23:38: the same
  /// chat page). The same request as before: his words alone, or the title
  /// without any. [receipt]: the ride, on the card.
  const SupportChat.receipt({
    super.key,
    required SupportRideDetails this.receipt,
    required SupportRide this.ride,
    required SupportMessageSender this.send,
  }) : issue = null,
       topic = null,
       contact = null,
       sendHelp = null,
       sendTopic = null,
       initialText = '',
       onOver = null;

  final SupportRideDetails? receipt;

  /// Whether the page before this one (Select a ride) is done: the message is
  /// sent, or its topic is closed.
  final ValueChanged<bool>? onOver;

  final SupportRide? ride;
  final String? issue;

  /// v0.18.15 (owner "Both"): an admin topic code (contract.json#support
  /// .categories) the rider picked; the ticket is opened on that topic.
  final String? topic;

  /// Defaults to the support address this build was given, if any.
  final SupportContact? contact;

  /// Defaults to the ride dispute endpoint.
  final SupportMessageSender? send;

  /// A help request without a ride (contract v0.9.0: a support ticket,
  /// category help). Defaults to `POST /support/tickets` on movera-server;
  /// the demo transport has no tickets, so there the screen keeps its ride
  /// list and email way.
  final SupportHelpSender? sendHelp;

  /// v0.18.15: opens the ticket on [topic]; defaults to POST /support/tickets.
  final SupportTopicSender? sendTopic;

  /// Job 19, N8: words the rider already wrote on a ticket that closed.
  final String initialText;

  /// The trip id a Support row stands for (History keys on-demand rides as
  /// `ondemand-<tripId>`). Null when the row has no id.
  static String? tripIdOf(SupportRide? ride) =>
      SupportController.tripIdOf(ride);

  @override
  State<SupportChat> createState() => _SupportChatState();
}

class _SupportChatState extends State<SupportChat> {
  final _story = GlobalKey<SupportStoryState>();

  late final TextEditingController _detail = TextEditingController(
    text: widget.initialText.isEmpty ? SupportDraft.take() : widget.initialText,
  );
  bool _sending = false;
  bool _sent = false;

  /// The last try was refused because the topic is closed.
  bool _topicClosed = false;
  String? _sentText;
  String? _error;

  /// Job 19, N3: one for the screen, so a second try keeps its key.
  final SupportTicketRepository _tickets = SupportTicketRepository();

  /// Report an issue with the receipt.
  bool get _receipt => widget.receipt != null;

  String get _reason =>
      _receipt ? 'receipt_issue' : SelectIssue.codeFor(widget.issue);

  String? get _tripId => SupportChat.tripIdOf(widget.ride);

  SupportHelpSender? get _helpSender {
    final custom = widget.sendHelp;
    if (custom != null) return custom;
    if (!_tickets.available) return null;
    return ({required String text}) => _tickets.open(
      category: 'help',
      subject: SupportTicketRepository.subjectOf(
        text,
        fallback: context.l10n.supportHelp,
      ),
      text: text,
    );
  }

  /// SC-9: where this chat's words are kept on the phone.
  late final String _draftChat = SupportDraft.newChat(
    widget.topic ?? _reason,
    _tripId,
  );

  /// SC-9: the words kept are put back only when nothing was typed yet.
  bool _draftRead = false;

  @override
  void initState() {
    super.initState();
    _detail.addListener(_onDetailChanged);
    unawaited(_readDraft());
    unawaited(_readAi());
  }

  /// Whether the AI answers first: only for the look of the start.
  Future<void> _readAi() async {
    try {
      await _tickets.topics();
      if (mounted && _tickets.aiFirst != null) setState(() {});
    } catch (_) {
      // Not known: the start without an AI.
    }
  }

  Future<void> _readDraft() async {
    final kept = _detail.text.isEmpty
        ? await SupportDraft.read(_draftChat)
        : '';
    if (!mounted) return;
    _draftRead = true;
    if (kept.isNotEmpty && _detail.text.isEmpty) {
      _detail.text = kept;
    } else {
      _keepDraft();
    }
  }

  /// After sending the box is empty, so the kept words go too.
  void _keepDraft() {
    if (_draftRead && !_topicClosed) {
      unawaited(SupportDraft.write(_draftChat, _detail.text));
    }
  }

  @override
  void dispose() {
    _detail
      ..removeListener(_onDetailChanged)
      ..dispose();
    super.dispose();
  }

  /// Why a message was not sent. A closed topic keeps the words for the
  /// next topic the rider picks.
  String _errorText(Object error) {
    _topicClosed = SupportDraft.isTopicClosed(error);
    widget.onOver?.call(_topicClosed);
    if (_topicClosed) {
      SupportDraft.keep(_detail.text, ride: widget.ride);
      // SC-9: the words go with the rider to the next topic, so this closed
      // chat keeps none on the phone.
      unawaited(SupportDraft.write(_draftChat, ''));
      return widget.issue == null && !_receipt
          ? context.l10n.supportTopicClosed
          : context.l10n.supportTopicClosedNoChooser;
    }
    return error is RideDisputeNotServed
        ? context.l10n.reportNotOnServer
        : supportLimitText(context.l10n, error) ??
              (_receipt
                  ? context.l10n.issueSubmitFailed
                  : context.l10n.supportSendFailed);
  }

  void _onDetailChanged() {
    if (_topicClosed) SupportDraft.keep(_detail.text, ride: widget.ride);
    _keepDraft();
    if (mounted) setState(() {});
  }

  bool get _canSubmit =>
      !_sending &&
      !_sent &&
      (widget.issue != null || _receipt || _detail.text.trim().isNotEmpty);

  /// Sent (owner 2026-12-25: "after send it open conversation"): the ticket
  /// the server made opens at once. Where the server makes none, the page
  /// says that the message was sent, with [below] in the rider's bubble.
  void _done(Object? answer, String words, {String? below}) {
    if (!mounted) {
      // The rider left while it was sent: the kept words go all the same.
      unawaited(SupportDraft.write(_draftChat, ''));
      return;
    }
    _sent = true;
    _detail.clear();
    if (answer is SupportTicketView && answer.id.isNotEmpty) {
      openSupportConversation(
        context,
        answer.withFirstMessage(words),
        repository: _tickets,
        ride: widget.ride,
        // His own words went without the title of the receipt report.
        opening: _story.currentState?.opening(
          told: !_receipt || words == _chosen,
        ),
      );
      return;
    }
    widget.onOver?.call(true);
    final own = below ?? words;
    setState(() {
      _sending = false;
      _sentText = own.isEmpty ? null : own;
    });
  }

  Future<void> _submit() async {
    final topic = widget.topic;
    if (topic != null) {
      await _submitTopic(topic);
      return;
    }
    final tripId = _tripId;
    final help = tripId == null ? _helpSender : null;
    if ((tripId == null && help == null) || !_canSubmit) return;
    final detail = _detail.text.trim();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      if (help != null) {
        _done(await help(text: detail), detail);
        return;
      }
      final rideId = tripId!;
      final reason = _reason;
      final words = [
        if (widget.issue != null) widget.issue!,
        if (detail.isNotEmpty) detail,
      ].join('\n');
      final send =
          widget.send ??
          ({required String rideId, required String reason, String? detail}) =>
              AppScope.instance.rideComplete.submitDispute(
                rideId: rideId,
                reason: reason,
                detail: detail,
              );
      _done(
        await send(rideId: rideId, reason: reason, detail: words),
        // Without words the title is what was sent.
        _receipt && words.isEmpty ? _chosen! : words,
        below: detail,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _errorText(error);
      });
    }
  }

  /// The ticket carries the trip id, and its text and subject the ride, as
  /// "Get help with this ride" writes them, so support sees both.
  Future<Object?> _sendTopic(String topic, String words) async {
    final ride = widget.ride;
    final trip = ride?.reservation;
    final details = SupportRideDetails.of(ride);
    final l = context.l10n;
    final label = supportTopicLabel(l, topic);
    final text = ride == null || trip == null
        ? words
        : SupportRideDetails.message(
            trip,
            SupportRideDetails.priceOf(ride),
            words,
          );
    final send =
        widget.sendTopic ??
        ({String? tripId, required String category, required String text}) =>
            _tickets.open(
              tripId: tripId,
              category: category,
              subject: SupportTicketRepository.subjectOf(
                details == null
                    ? words
                    : '$label · ${rideNameFor(trip!.categoryName)} · '
                          '${SupportRideDetails.whenOf(trip)}',
                fallback: label,
              ),
              text: text,
            );
    try {
      return await send(tripId: _tripId, category: topic, text: text);
    } on ApiError catch (error) {
      // A ride the server does not know must never stop a message (safety):
      // it goes without the trip id; the ride still stands in the text.
      if (_tripId == null || error.detail != 'trip_not_found') rethrow;
      return send(category: topic, text: text);
    }
  }

  /// v0.18.15 (owner "Both"): a ticket on the picked admin topic, with the
  /// ride when there is one.
  Future<void> _submitTopic(String topic) async {
    final detail = _detail.text.trim();
    if (detail.isEmpty || _sending || _sent) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      _done(await _sendTopic(topic, detail), detail);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _errorText(error);
      });
    }
  }

  /// What he picked on the page before; null after a closed conversation,
  /// whose words go on here.
  String? get _chosen {
    final topic = widget.topic;
    if (widget.issue case final issue?) return issue;
    if (_receipt) return context.l10n.reportReceiptIssue;
    if (topic != null) return supportTopicLabel(context.l10n, topic);
    return widget.initialText.isEmpty
        ? context.l10n.supportSomethingElse
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final canSend = _tripId != null || _helpSender != null;
    final contact = widget.contact ?? const SupportContact();
    final script = AppScope.instance.support.chat(
      ride: canSend ? ride : null,
      ticket: ride == null && _helpSender != null,
    );
    return SupportStory(
      ai: _tickets.aiFirst,
      key: _story,
      name: 'support',
      ride: widget.receipt ?? SupportRideDetails.of(ride),
      line: ride?.title,
      chosen: canSend ? _chosen : widget.issue,
      instead: canSend ? null : script.welcome,
      after: [
        if (_sent) ...[
          if (_sentText case final text?) SupportBubble(text: text),
          SupportBubble(
            key: const ValueKey('support-message-sent'),
            text: script.followUp,
            mine: false,
          ),
        ],
      ],
      foot: SupportWriteBar(
        error: switch (_error) {
          final error? => SupportErrorLine(
            error,
            key: ValueKey(
              _receipt ? 'receipt-dispute-error' : 'support-message-error',
            ),
          ),
          null => null,
        },
        field: !canSend
            ? _noRideActions(context, contact)
            : _sent && !_sending
            ? _doneButton(context)
            : _composer(),
      ),
    );
  }

  Widget _composer() => SupportWriteField(
    fieldKey: ValueKey(
      _receipt ? 'receipt-dispute-detail' : 'support-message-field',
    ),
    sendKey: ValueKey(
      _receipt ? 'receipt-dispute-submit' : 'support-message-send',
    ),
    controller: _detail,
    hint: _receipt
        ? context.l10n.reportReceiptIssueHint
        : widget.issue == null
        ? context.l10n.supportTellWhatHappened
        : context.l10n.supportAddDetails,
    sendLabel: context.l10n.supportSendToMovera,
    enabled: !_sending,
    sending: _sending,
    onSend: _canSubmit ? _submit : null,
    onDone: () {
      if (_canSubmit) unawaited(_submit());
    },
  );

  Widget _doneButton(BuildContext context) => _wideButton(
    label: context.l10n.done,
    onPressed: () => Navigator.pop(context),
  );

  Widget _noRideActions(BuildContext context, SupportContact contact) {
    if (contact.available) {
      return _wideButton(
        label: context.l10n.supportEmail,
        onPressed: () async {
          final opened = await contact.openEmail(
            subject: context.l10n.supportEmailSubject,
          );
          if (!opened && context.mounted) {
            MoveraToast.show(
              context,
              context.l10n.supportNoMailApp(contact.email),
            );
          }
        },
      );
    }
    return _wideButton(
      label: context.l10n.supportChooseRide,
      onPressed: () => guardedPush(context, _step(const SelectSupportRide())),
    );
  }

  Widget _wideButton({
    required String label,
    required VoidCallback onPressed,
  }) => SupportWideButton(label: label, onPressed: onPressed);
}
