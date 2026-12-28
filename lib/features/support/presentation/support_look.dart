part of 'support.dart';

/// "Messages" (white) and the help topics (grey, with their arrow): a pill
/// in a 44 pt area.
class _LookPill extends StatelessWidget {
  const _LookPill({
    required this.label,
    required this.onTap,
    this.white = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool white;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      customBorder: const StadiumBorder(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: white ? 16 : 0,
            vertical: white ? 6 : 4,
          ),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: white ? RiderLook.softButton : RiderLook.card,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: white ? 34 / 3 : 44 / 3,
                vertical: white ? 7 : 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: moveraFont(
                        fontSize: white ? 40 / 3 : 43 / 3,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: RiderLook.ink,
                      ),
                    ),
                  ),
                  if (!white) ...[
                    const SizedBox(width: 6),
                    const RiderChevron(size: 13, color: RiderLook.muted),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// No rides yet, or a history that could not be read, in the grey card.
Widget _lookNote(String drawing, String title, String subtitle) => RiderRowCard(
  children: [
    RiderRow(
      leading: SizedBox(
        width: 92 / 3,
        child: Center(child: RiderIconSpot(drawing, box: 24, size: 38)),
      ),
      title: title,
      subtitle: subtitle,
    ),
  ],
);

/// One ride to ask about: the Movera car, where, when and the price.
class _LookRideCard extends StatelessWidget {
  const _LookRideCard({
    super.key,
    required this.ride,
    required this.onTap,
    this.side = 24,
    this.arrow = false,
  });

  final double side;

  /// Select a ride: the arrow at the end.
  final bool arrow;
  final SupportRide ride;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Material(
          color: RiderLook.card,
          borderRadius: BorderRadius.circular(RiderLook.cardRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 84),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(17, 10, 14, 10),
                child: Row(
                  children: [
                    const RiderStickerIcon(RiderSticker.carHeadset, size: 58),
                    SizedBox(width: arrow ? 11 : 21),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RiderWholeWords(
                            ride.title,
                            style: RiderRow.titleStyle.copyWith(fontSize: 15),
                          ),
                          Text(ride.whenLabel, style: RiderRow.subtitleStyle),
                          Text(ride.priceLabel, style: RiderRow.subtitleStyle),
                        ],
                      ),
                    ),
                    if (arrow) ...[
                      const SizedBox(width: 10),
                      const RiderChevron(),
                    ],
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

RiderLineIcon supportTopicIcon(String code) => switch (code) {
  'ride_dispute' => RiderLineIcon.helpRide,
  'help' => RiderLineIcon.helpApp,
  'lost_item' => RiderLineIcon.helpBag,
  'payment' => RiderLineIcon.helpCard,
  'account' => RiderLineIcon.helpPaper,
  'safety' => RiderLineIcon.helpShield,
  _ => RiderLineIcon.helpChat,
};

/// The admin topics as white rows.
class _LookTopics extends StatelessWidget {
  const _LookTopics({
    super.key,
    required this.topics,
    required this.open,
    this.onRetry,
  });

  final List<String> topics;
  final void Function(String code) open;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final code in topics)
        RiderLineRow(
          key: ValueKey('support-topic-$code'),
          icon: supportTopicIcon(code),
          side: 20,
          weight: FontWeight.w500,
          title: supportTopicLabel(context.l10n, code),
          onTap: () => open(code),
        ),
      if (onRetry != null)
        RiderTextLink(
          context.l10n.tryAgain,
          key: const ValueKey('support-topics-retry'),
          onPressed: onRetry,
        ),
    ],
  );
}

/// Greener rides and About Movera: the text on a grey card and the button.
class _LookArticle extends StatelessWidget {
  const _LookArticle(this.article);

  final HelpArticle article;

  @override
  Widget build(BuildContext context) => RiderFixedTopPage(
    title: article.title,
    backLabel: context.l10n.back,
    onBack: () => Navigator.pop(context),
    child: ListView(
      padding: EdgeInsets.only(
        top: RiderFixedTopPage.over(context) + RiderTopCard.over,
        bottom: RiderPageFrame.end(context),
      ),
      children: [
        RiderTopCard(
          sticker: article.sticker!,
          text: article.subtitle ?? article.body,
          small: article.subtitle == null,
        ),
        // Greener rides: the text is the card. About: under it.
        if (article.subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 40 / 3, 20, 0),
            child: Text(article.body, style: RiderTextCard.bodyStyle),
          ),
        const SizedBox(height: 44 / 3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: RiderLook.side),
          child: RiderRoundButton(
            label: context.l10n.supportOptions,
            height: 50,
            fontSize: 16,
            onPressed: () => guardedPush(
              context,
              RightToLeftTransition(const HowCanWeHelp()),
            ),
          ),
        ),
      ],
    ),
  );
}
