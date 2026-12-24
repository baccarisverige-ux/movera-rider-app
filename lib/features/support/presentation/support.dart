import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/features/support/presentation/support_limits.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/ride_complete/domain/ride_dispute_not_served.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/application/support_draft.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/domain/support.dart';
import 'package:movera_rider/features/support/presentation/support_tickets.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';
part 'support_widgets.dart';

/// Loads the rides Support can be asked about.
typedef SupportRidesLoader = Future<List<SupportRide>> Function();

class SupportHome extends StatelessWidget {
  const SupportHome({super.key, this.loadRides, this.contact});

  /// Defaults to the rider's ride history (FLOW-8).
  final SupportRidesLoader? loadRides;

  /// Defaults to the support address this build was given, if any.
  final SupportContact? contact;

  static const Color ink = Color(0xFF1D252C);
  static const Color muted = Color(0xFF5C656C);
  static const Color line = Color(0xFFE7EBEE);
  static const Color accent = Color(0xFF2D5878);
  static const Color cta = Color(0xFF11181D);
  static const Color soft = Color(0xFFF4F6F8);
  static const Color accentSoft = Color(0xFFEAF2F8);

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
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: ink),
                  tooltip: context.l10n.close,
                ),
                // 3B job 5: the pill has the whole free width, on the right
                // (a Spacer took half of it: "Meddel…" at 320 in Swedish).
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _PillButton(
                      icon: Icons.mail_outline_rounded,
                      label: context.l10n.supportMessages,
                      onTap: () => guardedPush(
                        context,
                        RightToLeftTransition(const SupportMessages()),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.supportHelp,
                        style: text(
                          34,
                          weight: FontWeight.w700,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.l10n.supportWhatHelp,
                        style: text(16, color: muted),
                      ),
                      // v0.10.0: the Help text published from Content.
                      if (AppScope.instance.content.help case final help?) ...[
                        const SizedBox(height: 14),
                        Text(
                          help.title,
                          key: const Key('content-help-title'),
                          style: text(15, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          help.textIn(L10n.code),
                          key: const Key('content-help-text'),
                          style: text(14, color: muted, height: 1.4),
                        ),
                      ],
                    ],
                  ),
                ),
                const _TeamAvatars(),
              ],
            ),
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.supportSelectARide,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text(16, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                MoveraHitArea(
                  label: context.l10n.supportViewAllRides,
                  onTap: () => guardedPush(
                    context,
                    RightToLeftTransition(
                      SelectSupportRide(loadRides: loadRides),
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      context.l10n.supportViewAll,
                      style: text(14, weight: FontWeight.w500, color: muted),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _SupportRides(
              load: loadRides ?? rides,
              builder: (context, all) {
                final recent = all.take(3).toList();
                if (recent.isEmpty) {
                  return _EmptyCard(
                    icon: Icons.inbox_outlined,
                    title: context.l10n.supportNoRidesToReview,
                    subtitle: context.l10n.supportRidesAppearHere,
                  );
                }
                return Column(
                  children: [
                    for (final ride in recent)
                      _RideCard(
                        ride: ride,
                        onTap: () => guardedPush(
                          context,
                          RightToLeftTransition(SelectIssue(ride: ride)),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            Text(
              context.l10n.supportBrowseTopics,
              style: text(16, weight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _TopicChip(
                  label: context.l10n.rides,
                  onTap: () => guardedPush(
                    context,
                    RightToLeftTransition(
                      SelectSupportRide(loadRides: loadRides),
                    ),
                  ),
                ),
                _TopicChip(
                  label: context.l10n.payments,
                  onTap: () => guardedPush(
                    context,
                    RightToLeftTransition(
                      HelpArticle(
                        title: context.l10n.supportPaymentsTitle,
                        body: context.l10n.supportPaymentsBody,
                      ),
                    ),
                  ),
                ),
                _TopicChip(
                  label: context.l10n.navAccount,
                  onTap: () => guardedPush(
                    context,
                    RightToLeftTransition(
                      HelpArticle(
                        title: context.l10n.supportAccountTitle,
                        body: context.l10n.supportAccountBody,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // A1 live fix (owner "Both"): the admin topics on Help's first
            // screen, below the chips; nothing removed, no second "Other".
            const SizedBox(height: 12),
            SupportTopicLines(otherWhenFailed: true, loadRides: loadRides),
            const SizedBox(height: 28),
            Text(
              context.l10n.supportSomethingElse,
              style: text(16, weight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _ActionCard(
              title: context.l10n.supportMessaging,
              icon: Icons.headset_mic_rounded,
              onTap: () => guardedPush(
                context,
                RightToLeftTransition(const HowCanWeHelp()),
              ),
            ),
            const SizedBox(height: 10),
            _ActionCard(
              title: context.l10n.supportBrowseArticles,
              icon: Icons.menu_book_rounded,
              onTap: () => guardedPush(
                context,
                RightToLeftTransition(const HelpArticles()),
              ),
            ),
            if (support.available) ...[
              const SizedBox(height: 10),
              _ActionCard(
                title: context.l10n.supportEmail,
                icon: Icons.mail_outline_rounded,
                onTap: () async {
                  final opened = await support.openEmail(
                    subject: context.l10n.supportEmailSubject,
                  );
                  if (!opened && context.mounted) {
                    MoveraToast.show(
                      context,
                      context.l10n.supportNoMailApp(support.email),
                    );
                  }
                },
              ),
            ],
            const SizedBox(height: 10),
            _ActionCard(
              title: context.l10n.supportCases,
              icon: Icons.forum_outlined,
              onTap: () => guardedPush(
                context,
                RightToLeftTransition(const SupportMessages()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HowCanWeHelp extends StatelessWidget {
  const HowCanWeHelp({super.key});

  @override
  Widget build(BuildContext context) {
    return _SupportScaffold(
      title: context.l10n.supportHowHelp,
      trailing: _exit(context),
      child: ListView(
        children: [
          _LineItem(
            icon: Icons.directions_car_filled_outlined,
            title: context.l10n.supportHelpWithRide,
            onTap: () => guardedPush(
              context,
              RightToLeftTransition(const SelectSupportRide()),
            ),
          ),
          _LineItem(
            icon: Icons.chat_bubble_outline_rounded,
            title: context.l10n.supportSomethingElse,
            onTap: () => guardedPush(
              context,
              RightToLeftTransition(const SupportChat()),
            ),
          ),
          const SupportTopicLines(),
        ],
      ),
    );
  }
}

class SelectSupportRide extends StatelessWidget {
  const SelectSupportRide({super.key, this.loadRides, this.topic});

  /// Defaults to the rider's ride history (FLOW-8).
  final SupportRidesLoader? loadRides;

  /// Order 12:38 UTC 24 Dec: a topic that needs the exact ride
  /// ([supportTopicNeedsRide], lost_item): the picked ride opens the message
  /// on that topic, not the ride's problems. Null: as before.
  final String? topic;

  @override
  Widget build(BuildContext context) {
    return _SupportScaffold(
      title: context.l10n.supportSelectRide,
      trailing: _exit(context),
      child: _SupportRides(
        load: loadRides ?? SupportHome.rides,
        builder: (context, rides) => _list(context, rides),
      ),
    );
  }

  Widget _list(BuildContext context, List<SupportRide> rides) {
    final grouped = <String, List<SupportRide>>{};
    for (final ride in rides) {
      grouped.putIfAbsent(ride.monthTitle, () => []).add(ride);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (grouped.isEmpty)
          _EmptyCard(
            icon: Icons.event_busy_outlined,
            title: context.l10n.supportNoRidesYet,
            subtitle: context.l10n.supportRidesAppearHere,
          )
        else
          for (final entry in grouped.entries) ...[
            Text(
              entry.key,
              style: SupportHome.text(16, weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            for (final ride in entry.value)
              _RideRow(
                ride: ride,
                onTap: () => guardedPush(
                  context,
                  RightToLeftTransition(
                    topic == null
                        ? SelectIssue(ride: ride)
                        : SupportChat(ride: ride, topic: topic),
                  ),
                ),
              ),
            const SizedBox(height: 16),
          ],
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
    return _SupportScaffold(
      title: '',
      trailing: _exit(context),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          _CompactTrip(ride: ride),
          const SizedBox(height: 28),
          Text(
            context.l10n.supportSelectIssue,
            style: SupportHome.text(22, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final issue in issues)
            _LineItem(
              title: issue,
              onTap: () => guardedPush(
                context,
                RightToLeftTransition(SupportChat(ride: ride, issue: issue)),
              ),
            ),
          _LineItem(
            title: context.l10n.supportSomethingElse,
            accent: true,
            onTap: () => guardedPush(
              context,
              RightToLeftTransition(SupportChat(ride: ride)),
            ),
          ),
          SupportTopicLines(ride: ride),
        ],
      ),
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
    return _SupportScaffold(
      title: context.l10n.helpArticles,
      trailing: _exit(context),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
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
      ),
    );
  }
}

class HelpArticle extends StatelessWidget {
  const HelpArticle({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return _SupportScaffold(
      title: title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  backgroundColor: SupportHome.cta,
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
        ),
      ),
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
    return _SupportScaffold(
      title: context.l10n.supportMessagesTitle,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
              icon: Icons.forum_outlined,
              title: context.l10n.supportCasesNotListed,
              subtitle: context.l10n.supportActiveBody,
            ),
        ],
      ),
    );
  }
}

/// Sends a rider's message about a ride to Movera (`POST
/// /rides/{id}/disputes`, the same review queue as "Report an issue" on the
/// receipt).
typedef SupportMessageSender =
    Future<void> Function({
      required String rideId,
      required String reason,
      String? detail,
    });

/// Sends a help request that is not about one ride.
typedef SupportHelpSender = Future<void> Function({required String text});

/// v0.18.15: opens a ticket on an admin topic (tests replace it).
typedef SupportTopicSender =
    Future<Object?> Function({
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

/// Order 12:38 UTC 24 Dec (owner's decision): a lost or found item is
/// always about one ride. The rider picks it first, at every door, and the
/// ticket carries its tripId so the admin can open the trip.
bool supportTopicNeedsRide(String? code) => code == 'lost_item';

/// v0.18.15 (owner "Both"): the admin topics that are on, below the existing
/// lines; "other" is left out because "Something else" is already there.
class SupportTopicLines extends StatefulWidget {
  const SupportTopicLines({
    super.key,
    this.ride,
    this.load,
    this.otherWhenFailed = false,
    this.all = false,
    this.loadRides,
  });

  final SupportRide? ride;

  /// The rides a topic that needs the exact ride is picked from (default:
  /// the rider's rides from the server, as Support's ride list).
  final SupportRidesLoader? loadRides;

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
      return Column(
        key: const ValueKey('support-topic-lines'),
        children: [
          for (final code in topics)
            _LineItem(
              key: ValueKey('support-topic-$code'),
              title: supportTopicLabel(context.l10n, code),
              // Order 12:38: lost_item asks for the exact ride first.
              onTap: () => guardedPush(
                context,
                RightToLeftTransition(
                  widget.ride == null && supportTopicNeedsRide(code)
                      ? SelectSupportRide(
                          loadRides: widget.loadRides,
                          topic: code,
                        )
                      : SupportChat(ride: widget.ride, topic: code),
                ),
              ),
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
  });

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
  static String? tripIdOf(SupportRide? ride) {
    final id = ride?.id?.trim();
    if (id == null || id.isEmpty) return null;
    const prefix = 'ondemand-';
    final trip = id.startsWith(prefix) ? id.substring(prefix.length) : id;
    return trip.isEmpty ? null : trip;
  }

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

  @override
  void initState() {
    super.initState();
    _detail.addListener(_onDetailChanged);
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
    if (_topicClosed) {
      SupportDraft.keep(_detail.text);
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
    if (_topicClosed) SupportDraft.keep(_detail.text);
    if (mounted) setState(() {});
  }

  bool get _canSubmit =>
      !_sending &&
      !_sent &&
      (widget.issue != null || _detail.text.trim().isNotEmpty);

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
        await help(text: detail);
        if (!mounted) return;
        setState(() {
          _sending = false;
          _sent = true;
          _sentText = detail;
        });
        _detail.clear();
        return;
      }
      final rideId = tripId!;
      final send =
          widget.send ??
          ({required String rideId, required String reason, String? detail}) =>
              AppScope.instance.rideComplete.submitDispute(
                rideId: rideId,
                reason: reason,
                detail: detail,
              );
      await send(
        rideId: rideId,
        reason: SelectIssue.codeFor(widget.issue),
        detail: [
          if (widget.issue != null) widget.issue!,
          if (detail.isNotEmpty) detail,
        ].join('\n'),
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
        _sentText = detail.isEmpty ? null : detail;
      });
      _detail.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _errorText(error);
      });
    }
  }

  /// v0.18.15 (owner "Both"): a ticket on the picked admin topic, with the
  /// ride when there is one.
  Future<void> _submitTopic(String topic) async {
    final detail = _detail.text.trim();
    if (detail.isEmpty || _sending || _sent) return;
    if (supportTopicNeedsRide(topic) && _tripId == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await (widget.sendTopic ??
          ({String? tripId, required String category, required String text}) =>
              _tickets.open(
                tripId: tripId,
                category: category,
                subject: SupportTicketRepository.subjectOf(
                  text,
                  fallback: supportTopicLabel(context.l10n, category),
                ),
                text: text,
              ))(tripId: _tripId, category: topic, text: detail);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = true;
        _sentText = detail;
      });
      _detail.clear();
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
    // Order 12:38: a topic that needs the exact ride is sent only with it;
    // without one the page offers the ride list.
    final canSend = supportTopicNeedsRide(widget.topic)
        ? _tripId != null
        : _tripId != null || _helpSender != null;
    final contact = widget.contact ?? const SupportContact();
    final script = AppScope.instance.support.chat(
      ride: canSend ? ride : null,
      ticket: ride == null && _helpSender != null,
    );
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
              // 3B job 3: one row as before; at the largest text, where
              // the row does not fit, the Close pill goes under the title.
              child: OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                overflowAlignment: OverflowBarAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: SupportHome.ink,
                        ),
                        tooltip: context.l10n.close,
                      ),
                      Flexible(
                        child: Text(
                          context.l10n.supportHelp,
                          style: SupportHome.text(18, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  _PillButton(
                    label: context.l10n.close,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: SupportHome.line),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                children: [
                  if (ride != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: SupportHome.accentSoft,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFD5E3EC)),
                      ),
                      child: _RideCard(ride: ride, compact: true),
                    ),
                    const SizedBox(height: 18),
                  ],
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

  Widget _composer() {
    return TextField(
      keyboardAppearance: MoveraKeyboard.appearance,
      autocorrect: MoveraKeyboard.autocorrect,
      enableSuggestions: MoveraKeyboard.enableSuggestions,
      key: const ValueKey('support-message-field'),
      controller: _detail,
      enabled: !_sending,
      minLines: 1,
      maxLines: 4,
      textInputAction: MoveraKeyboard.action,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        hintText: widget.issue == null
            ? context.l10n.supportTellWhatHappened
            : context.l10n.supportAddDetails,
        hintStyle: SupportHome.text(14, color: SupportHome.muted),
        filled: true,
        fillColor: SupportHome.soft,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
        suffixIcon: _sending
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : IconButton(
                key: const ValueKey('support-message-send'),
                tooltip: context.l10n.supportSendToMovera,
                onPressed: _canSubmit ? _submit : null,
                icon: Icon(
                  Icons.send_rounded,
                  color: _canSubmit ? SupportHome.ink : SupportHome.muted,
                ),
              ),
      ),
    );
  }

  Widget _doneButton(BuildContext context) => _wideButton(
    label: context.l10n.done,
    onPressed: () => Navigator.pop(context),
  );

  Widget _noRideActions(BuildContext context, SupportContact contact) {
    final topic = widget.topic;
    if (supportTopicNeedsRide(topic)) {
      return _wideButton(
        label: context.l10n.supportChooseRide,
        onPressed: () => Navigator.of(context).pushReplacement(
          RightToLeftTransition(SelectSupportRide(topic: topic)),
        ),
      );
    }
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
      onPressed: () => guardedPush(
        context,
        RightToLeftTransition(const SelectSupportRide()),
      ),
    );
  }

  Widget _wideButton({required String label, required VoidCallback onPressed}) {
    return ButtonMinHeight(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: SupportHome.cta,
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
