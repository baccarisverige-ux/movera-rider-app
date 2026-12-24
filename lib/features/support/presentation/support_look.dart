part of 'support.dart';

/// "Messages" (white) and the help topics (blue): a pill in a 44 pt area.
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
              color: white ? Colors.white : RiderLook.blueFill,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: white ? 34 / 3 : 44 / 3,
                vertical: white ? 7 : 8,
              ),
              child: Text(
                label,
                style: moveraFont(
                  fontSize: white ? 40 / 3 : 43 / 3,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  // A little darker than the kit's blue: 4.5 to 1 on the pill.
                  color: white ? RiderLook.ink : const Color(0xFF1B65C5),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// No rides yet, or a history that could not be read, in the grey card.
Widget _lookNote(IconData icon, String title, String subtitle) => RiderRowCard(
  children: [
    RiderRow(
      leading: SizedBox(
        width: 92 / 3,
        child: Icon(icon, color: RiderLook.slate, size: 24),
      ),
      title: title,
      subtitle: subtitle,
    ),
  ],
);

/// The admin topics as one grey card.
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
      if (topics.isNotEmpty)
        RiderRowCard(
          lineStart: 34 / 3,
          children: [
            for (final code in topics)
              RiderRow(
                key: ValueKey('support-topic-$code'),
                title: supportTopicLabel(context.l10n, code),
                onTap: () => open(code),
              ),
          ],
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
  Widget build(BuildContext context) => RiderPageFrame(
    backLabel: context.l10n.back,
    onBack: () => Navigator.pop(context),
    child: ListView(
      padding: EdgeInsets.only(bottom: RiderPageFrame.end(context)),
      children: [
        RiderPageHead(
          title: article.title,
          subtitle: article.subtitle,
          sticker: article.sticker,
        ),
        const SizedBox(height: 10),
        RiderTextCard(article.body),
        const SizedBox(height: 12),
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
