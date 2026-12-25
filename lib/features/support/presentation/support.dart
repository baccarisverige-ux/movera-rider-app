import 'dart:async';

import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/presentation/support_ride_card.dart';

import 'package:movera_rider/features/support/presentation/support_ride_details.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:movera_rider/shared/widgets/movera_calendar_sheet.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
part 'support_look.dart';
part 'support_ride_help.dart';
part 'support_select_ride.dart';
part 'support_widgets.dart';

/// Loads the rides Support can be asked about.
typedef SupportRidesLoader = Future<List<SupportRide>> Function();

class SupportHome extends StatelessWidget {
  const SupportHome({super.key, this.loadRides, this.contact});

  /// Defaults to the rider's ride history (FLOW-8).
  final SupportRidesLoader? loadRides;

  /// Defaults to the support address this build was given, if any.
  final SupportContact? contact;

  static const Color ink = RiderLook.ink;
  static const Color muted = Color(0xFF5C656C);
  static const Color line = RiderLook.line;
  static const Color accent = RiderLook.blueText;
  static const Color cta = RiderLook.ink;
  static const Color soft = RiderLook.card;
  static const Color accentSoft = RiderLook.blueFill;

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) {
    return moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static Future<List<SupportRide>> rides() =>
      AppScope.instance.support.loadRides();

  @override
  Widget build(BuildContext context) {
    final support = contact ?? const SupportContact();
    final l = context.l10n;
    final help = AppScope.instance.content.help;
    void open(Widget page) => guardedPush(context, RightToLeftTransition(page));
    return RiderFixedTopPage(
      title: l.supportHelp,
      close: true,
      backLabel: l.close,
      onBack: () => Navigator.pop(context),
      // 3B job 5: the pill has the whole free width, on the right.
      trailing: _LookPill(
        label: l.supportMessages,
        white: true,
        onTap: () => open(const SupportMessages()),
      ),
      child: ListView(
        padding: EdgeInsets.only(
          top: RiderFixedTopPage.over(context) + 12,
          bottom: RiderPageFrame.end(context),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.supportWhatHelp,
                    style: RiderPageHead.subtitleStyle,
                  ),
                ),
                const _TeamAvatars(),
              ],
            ),
          ),
          // v0.10.0: the Help text published from Content.
          if (help != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    help.title,
                    key: const Key('content-help-title'),
                    style: RiderRow.titleStyle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    help.textIn(L10n.code),
                    key: const Key('content-help-text'),
                    style: RiderTextCard.bodyStyle,
                  ),
                ],
              ),
            ),
          RiderGroupHeading(
            l.supportSelectARide,
            strong: true,
            top: 8,
            trailing: MoveraHitArea(
              label: l.supportViewAllRides,
              onTap: () => open(SelectSupportRide(loadRides: loadRides)),
              child: ExcludeSemantics(
                child: Text(
                  l.supportViewAll,
                  style: moveraFont(
                    fontSize: 40 / 3,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                    color: RiderLook.blueText,
                  ),
                ),
              ),
            ),
          ),
          _SupportRides(
            load: loadRides ?? rides,
            note: _lookNote,
            builder: (context, all) {
              final recent = all.take(3).toList();
              if (recent.isEmpty) {
                return _lookNote(
                  RiderSticker.carHeadset.asset,
                  l.supportNoRidesToReview,
                  l.supportRidesAppearHere,
                );
              }
              return Column(
                children: [
                  for (final (i, ride) in recent.indexed) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _LookRideCard(
                      ride: ride,
                      onTap: () => open(SelectIssue(ride: ride)),
                    ),
                  ],
                ],
              );
            },
          ),
          RiderGroupHeading(l.supportBrowseTopics, strong: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              spacing: 20 / 3,
              children: [
                _LookPill(
                  label: l.rides,
                  onTap: () => open(SelectSupportRide(loadRides: loadRides)),
                ),
                _LookPill(
                  label: l.payments,
                  onTap: () => open(
                    HelpArticle(
                      title: l.supportPaymentsTitle,
                      body: l.supportPaymentsBody,
                    ),
                  ),
                ),
                _LookPill(
                  label: l.navAccount,
                  onTap: () => open(
                    HelpArticle(
                      title: l.supportAccountTitle,
                      body: l.supportAccountBody,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // A1 live fix (owner "Both"): the admin topics on Help's first
          // screen, below the chips; nothing removed, no second "Other".
          const SizedBox(height: 6),
          SupportTopicLines(
            otherWhenFailed: true,
            cards: true,
            loadRides: loadRides,
          ),
          RiderGroupHeading(l.supportSomethingElse, strong: true, top: 24),
          Column(
            children: [
              RiderLineRow(
                icon: RiderLineIcon.helpChat,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportMessaging,
                onTap: () => open(const HowCanWeHelp()),
              ),
              RiderLineRow(
                icon: RiderLineIcon.helpBook,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportBrowseArticles,
                onTap: () => open(const HelpArticles()),
              ),
              if (support.available)
                RiderLineRow(
                  icon: RiderLineIcon.helpMail,
                  side: 20,
                  weight: FontWeight.w500,
                  title: l.supportEmail,
                  onTap: () async {
                    final opened = await support.openEmail(
                      subject: l.supportEmailSubject,
                    );
                    if (!opened && context.mounted) {
                      MoveraToast.show(
                        context,
                        context.l10n.supportNoMailApp(support.email),
                      );
                    }
                  },
                ),
              RiderLineRow(
                icon: RiderLineIcon.helpChat,
                side: 20,
                weight: FontWeight.w500,
                title: l.supportCases,
                onTap: () => open(const SupportMessages()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HowCanWeHelp extends StatelessWidget {
  const HowCanWeHelp({super.key});

  @override
  Widget build(BuildContext context) {
    return _RideHelpPage(
      title: context.l10n.supportHowHelp,
      children: [
        _RideHelpRow(
          drawing: RiderPlainDrawing.car.asset,
          title: context.l10n.supportHelpWithRide,
          onTap: () => guardedPush(context, _step(const SelectSupportRide())),
        ),
        _RideHelpRow(
          drawing: RiderSticker.chat.asset,
          title: context.l10n.supportSomethingElse,
          onTap: () => guardedPush(context, _step(const SupportChat())),
        ),
        const SupportTopicLines(),
      ],
    );
  }
}

class SelectIssue extends StatelessWidget {
  const SelectIssue({super.key, required this.ride});

  final SupportRide ride;

  /// The issues in the app language, in the order of [_codes].
  static List<String> get issues => [
    L10n.current.issueChargedMore,
    L10n.current.issueChargedTwice,
    L10n.current.issueLostItem,
    L10n.current.issueRideWithoutMe,
    L10n.current.issueDriverExpectations,
    L10n.current.issueWaitFee,
    L10n.current.issueTips,
  ];

  static const _codes = [
    'charged_more_than_expected',
    'charged_twice',
    'lost_item',
    'ride_without_me',
    'driver_expectations',
    'wait_time_fee',
    'tips_question',
  ];

  /// The reason sent with the message for [issue] ("Something else" and
  /// free text: `other`).
  static String codeFor(String? issue) {
    final index = issue == null ? -1 : issues.indexOf(issue);
    return index < 0 ? 'other' : _codes[index];
  }

  @override
  Widget build(BuildContext context) {
    return RiderInsidePage(
      title: context.l10n.supportSelectIssue,
      trailing: _exit(context),
      children: [
        _CompactTrip(ride: ride),
        const SizedBox(height: 12),
        for (final issue in issues)
          _LineItem(
            title: issue,
            onTap: () => guardedPush(
              context,
              _step(SupportChat(ride: ride, issue: issue)),
            ),
          ),
        _LineItem(
          title: context.l10n.supportSomethingElse,
          accent: true,
          onTap: () => guardedPush(context, _step(SupportChat(ride: ride))),
        ),
        SupportTopicLines(ride: ride),
      ],
    );
  }
}

class HelpArticles extends StatelessWidget {
  const HelpArticles({super.key});

  /// (title, body) of each article, in the app language.
  static List<(String, String)> get topics {
    final l = L10n.current;
    return [
      (l.helpAboutTitle, l.helpAboutBody),
      (l.helpAppTitle, l.helpAppBody),
      (l.supportAccountTitle, l.supportAccountBody),
      (l.supportPaymentsTitle, l.supportPaymentsBody),
      (l.helpUsingTitle, l.helpUsingBody),
      (l.safetyTitle, l.helpSafetyBody),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return RiderInsidePage(
      title: context.l10n.helpArticles,
      trailing: _exit(context),
      side: 8,
      room: 8,
      children: [
        for (final topic in topics)
          _LineItem(
            title: topic.$1,
            onTap: () => guardedPush(
              context,
              RightToLeftTransition(
                HelpArticle(title: topic.$1, body: topic.$2),
              ),
            ),
          ),
      ],
    );
  }
}

class HelpArticle extends StatelessWidget {
  const HelpArticle({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.sticker,
  });

  final String title;
  final String body;

  /// Greener rides and About Movera (rider look): the grey line under the
  /// title and the sticker beside it.
  final String? subtitle;
  final RiderSticker? sticker;

  @override
  Widget build(BuildContext context) {
    if (sticker != null) return _LookArticle(this);
    return RiderInsidePage(
      title: title,
      children: [
        Text(body, style: SupportHome.text(15, height: 1.5)),
        const SizedBox(height: 24),
        ButtonMinHeight(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: () => guardedPush(
              context,
              RightToLeftTransition(const HowCanWeHelp()),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: RiderLook.ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
            child: Text(
              context.l10n.supportOptions,
              style: SupportHome.text(
                15.5,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SupportMessages extends StatelessWidget {
  const SupportMessages({super.key, this.canWrite = false});

  /// Job 19, F2: the topics to write about below the tickets. For a blocked
  /// rider, who has no other way to a new ticket.
  final bool canWrite;

  @override
  Widget build(BuildContext context) {
    return RiderInsidePage(
      title: context.l10n.supportMessagesTitle,
      room: 13,
      children: [
        // Contract v0.9.0: the rider's tickets and Movera's answers come
        // from movera-server. The demo transport has none (rider-u229: it
        // never says "No active cases" to a rider who just sent one).
        if (SupportTicketRepository().available) ...[
          const SupportTicketList(),
          if (canWrite) ...[
            const SizedBox(height: 16),
            const SupportTopicLines(all: true),
          ],
        ] else
          _EmptyCard(
            drawing: RiderSticker.chat.asset,
            title: context.l10n.supportCasesNotListed,
            subtitle: context.l10n.supportActiveBody,
          ),
      ],
    );
  }
}

/// A page on the way to a message (the ride, the issue, the message): gone
/// from under the conversation once it is sent.
const supportStep = RouteSettings(arguments: 'support-step');

RightToLeftTransition<void> _step(Widget page) =>
    RightToLeftTransition<void>(page, settings: supportStep);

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

/// A topic code in the rider's language (the same seven as the driver app).
String supportTopicLabel(AppLocalizations l, String code) => switch (code) {
  'ride_dispute' => l.supportTopicRideDispute,
  'help' => l.supportTopicHelp,
  'lost_item' => l.supportTopicLostItem,
  'payment' => l.supportTopicPayment,
  'account' => l.supportTopicAccount,
  'safety' => l.supportTopicSafety,
  _ => l.supportTopicOther,
};

/// v0.18.15 (owner "Both"): the admin topics that are on, below the existing
/// lines; "other" is left out because "Something else" is already there.
class SupportTopicLines extends StatefulWidget {
  const SupportTopicLines({
    super.key,
    this.ride,
    this.load,
    this.otherWhenFailed = false,
    this.all = false,
    this.cards = false,
    this.loadRides,
  });

  /// The rides to choose from; defaults to the rider's ride history.
  final SupportRidesLoader? loadRides;

  /// The lines in a grey card (Help's first page in the rider look).
  final bool cards;

  final SupportRide? ride;

  /// When the topics cannot be read: "other" and Try again. False on a page
  /// that has its own "Something else" line, where only Try again is added.
  final bool otherWhenFailed;

  /// "other" too, on a page without its own "Something else".
  final bool all;
  final Future<List<String>> Function()? load;

  @override
  State<SupportTopicLines> createState() => _SupportTopicLinesState();
}

class _SupportTopicLinesState extends State<SupportTopicLines> {
  late Future<List<String>> _topics = _load();

  Future<List<String>> _load() =>
      (widget.load ?? SupportTicketRepository().topics)();

  /// Owner 2026-12-25: a problem with a ride, a lost item, a payment and
  /// safety begin with the ride. Not when it is chosen already, and not for a
  /// blocked rider ([SupportTopicLines.all]), who has no list of rides.
  void _open(String code) {
    // A topic that was closed: the ride chosen for it is still chosen.
    final kept = widget.ride == null ? SupportDraft.takeRide() : null;
    // Never for Safety: a report must not name an earlier ride unasked.
    final ride = widget.ride ?? (code == 'safety' ? null : kept);
    unawaited(
      guardedPush(
        context,
        _step(
          ride == null && !widget.all && supportRideTopics.contains(code)
              ? SelectSupportRide(topic: code, loadRides: widget.loadRides)
              : SupportChat(ride: ride, topic: code),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: _topics,
    builder: (context, snapshot) {
      final error = snapshot.error;
      // Job 19: the server does not let this rider write.
      if (error is ApiError && error.detail == 'account_suspended') {
        return const SizedBox.shrink(key: ValueKey('support-topic-lines'));
      }
      final failed = snapshot.hasError;
      final topics = [
        for (final code in snapshot.data ?? const <String>[])
          if (widget.all || code != 'other') code,
        if (failed && (widget.all || widget.otherWhenFailed)) 'other',
      ];
      if (widget.cards) {
        return _LookTopics(
          key: const ValueKey('support-topic-lines'),
          topics: topics,
          open: _open,
          onRetry: failed
              ? () => setState(() {
                  _topics = _load();
                })
              : null,
        );
      }
      return Column(
        key: const ValueKey('support-topic-lines'),
        children: [
          for (final code in topics)
            _LineItem(
              key: ValueKey('support-topic-$code'),
              title: supportTopicLabel(context.l10n, code),
              onTap: () => _open(code),
            ),
          if (failed)
            TextButton(
              key: const ValueKey('support-topics-retry'),
              onPressed: () => setState(() {
                _topics = _load();
              }),
              child: Text(context.l10n.tryAgain),
            ),
        ],
      );
    },
  );
}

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
  });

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
    widget.topic ?? SelectIssue.codeFor(widget.issue),
    _tripId,
  );

  /// SC-9: the words kept are put back only when nothing was typed yet.
  bool _draftRead = false;

  @override
  void initState() {
    super.initState();
    _detail.addListener(_onDetailChanged);
    unawaited(_readDraft());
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
      return widget.issue == null
          ? context.l10n.supportTopicClosed
          : context.l10n.supportTopicClosedNoChooser;
    }
    return error is RideDisputeNotServed
        ? context.l10n.reportNotOnServer
        : supportLimitText(context.l10n, error) ??
              context.l10n.supportSendFailed;
  }

  void _onDetailChanged() {
    if (_topicClosed) SupportDraft.keep(_detail.text, ride: widget.ride);
    _keepDraft();
    if (mounted) setState(() {});
  }

  bool get _canSubmit =>
      !_sending &&
      !_sent &&
      (widget.issue != null || _detail.text.trim().isNotEmpty);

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
      final reason = SelectIssue.codeFor(widget.issue);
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
        words,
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
                          '${ReservationFormat.historyWhen(trip)}',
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

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final issue = widget.issue;
    final canSend = _tripId != null || _helpSender != null;
    final contact = widget.contact ?? const SupportContact();
    final script = AppScope.instance.support.chat(
      ride: canSend ? ride : null,
      ticket: ride == null && _helpSender != null,
    );
    return RiderFixedTopPage(
      title: context.l10n.supportHelp,
      backLabel: context.l10n.back,
      onBack: () => Navigator.pop(context),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  RiderFixedTopPage.over(context) + (ride == null ? 20 : 16),
                  16,
                  12,
                ),
                children: [
                  if (ride != null) ...[
                    _card(context, ride),
                    const SizedBox(height: 18),
                  ],
                  // The approved picture: only the card, then the words.
                  if (ride != null && widget.topic != null)
                    ..._sentWords(script.followUp)
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _MiraMark(),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                script.welcome,
                                style: SupportHome.text(15, height: 1.45),
                              ),
                              if (issue != null) ...[
                                const SizedBox(height: 14),
                                _Bubble(text: issue),
                              ],
                              if (canSend &&
                                  !_sent &&
                                  script.issueAck.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  script.issueAck,
                                  style: SupportHome.text(15, height: 1.45),
                                ),
                              ],
                              if (_sent) ...[
                                if (_sentText != null) ...[
                                  const SizedBox(height: 12),
                                  _Bubble(text: _sentText!),
                                ],
                                const SizedBox(height: 12),
                                Text(
                                  script.followUp,
                                  key: const ValueKey('support-message-sent'),
                                  style: SupportHome.text(15, height: 1.45),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text(
                  _error!,
                  key: const ValueKey('support-message-error'),
                  style: SupportHome.text(13, color: const Color(0xFFB42318)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: canSend
                  ? (_sent ? _doneButton(context) : _composer())
                  : _noRideActions(context, contact),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _sentWords(String followUp) => [
    if (_sent) ...[
      if (_sentText case final text?) SupportBubble(text: text),
      const SizedBox(height: 6),
      Text(
        followUp,
        key: const ValueKey('support-message-sent'),
        style: SupportHome.text(15, height: 1.45),
      ),
    ],
  ];

  /// The approved card (help-ride-first-1): what it is about and the ride.
  Widget _card(BuildContext context, SupportRide ride) {
    final l = context.l10n;
    final topic = widget.topic;
    final details = SupportRideDetails.of(ride);
    return SupportRideCard(
      title:
          widget.issue ??
          (topic == null
              ? l.supportSomethingElse
              : supportTopicLabel(l, topic)),
      ride: details,
      below: details == null ? '${ride.title} · ${ride.whenLabel}' : null,
      money: details == null ? ride.priceLabel : null,
    );
  }

  Widget _composer() => SupportWriteField(
    fieldKey: const ValueKey('support-message-field'),
    sendKey: const ValueKey('support-message-send'),
    controller: _detail,
    hint: widget.issue == null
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

  Widget _wideButton({required String label, required VoidCallback onPressed}) {
    return ButtonMinHeight(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: RiderLook.ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Text(
          label,
          style: SupportHome.text(
            15.5,
            weight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
