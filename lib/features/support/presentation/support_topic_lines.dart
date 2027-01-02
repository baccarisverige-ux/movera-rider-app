part of 'support.dart';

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
