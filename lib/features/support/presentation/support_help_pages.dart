part of 'support.dart';

class HowCanWeHelp extends StatelessWidget {
  const HowCanWeHelp({super.key});

  @override
  Widget build(BuildContext context) {
    SupportPages.mark(context);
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
    SupportPages.mark(context);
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
    SupportPages.mark(context);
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
    SupportPages.mark(context);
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
    return SupportChatPage(
      title: context.l10n.supportMessagesTitle,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          40 / 3,
          50 / 3,
          40 / 3,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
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
      ),
    );
  }
}
