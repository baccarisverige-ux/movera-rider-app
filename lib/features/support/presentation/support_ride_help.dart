part of 'support.dart';

/// The approved look of "How can we help you?" and "Select ride" (owner,
/// 2026-12-24, as Account): the fixed top with the name in the middle and
/// today's Exit, white rows with a thin line icon. The rows, their order and
/// what a tap does stay in support.dart.
class _RideHelpPage extends StatelessWidget {
  const _RideHelpPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RiderFixedTopPage(
    title: title,
    backLabel: context.l10n.back,
    onBack: () => Navigator.pop(context),
    trailing: TextButton(
      onPressed: () => Navigator.popUntil(context, AppRoutes.isHomeRoute),
      child: Text(
        context.l10n.supportExit,
        style: SupportHome.text(
          14,
          weight: FontWeight.w600,
          color: RiderLook.blueText,
        ),
      ),
    ),
    // The page slides under the top.
    child: ListView(
      padding: EdgeInsets.only(
        top: RiderFixedTopPage.over(context) + 12,
        bottom: RiderPageFrame.end(context),
      ),
      children: children,
    ),
  );
}

/// The icons these topics have on the approved Help page.
RiderLineIcon _topicLineIcon(String code) => switch (code) {
  'ride_dispute' => RiderLineIcon.helpRide,
  'help' => RiderLineIcon.helpApp,
  'lost_item' => RiderLineIcon.helpBag,
  'payment' => RiderLineIcon.helpCard,
  'account' => RiderLineIcon.helpPaper,
  'safety' => RiderLineIcon.helpShield,
  _ => RiderLineIcon.helpChat,
};

Widget _topicLineRow(Key key, String code, String title, VoidCallback onTap) =>
    RiderLineRow(
      key: key,
      icon: _topicLineIcon(code),
      title: title,
      onTap: onTap,
    );

/// "No rides yet" on the one grey card.
class _NoRidesCard extends StatelessWidget {
  const _NoRidesCard();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 11),
    child: RiderGreyCard(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 44 / 3, vertical: 12),
      child: Row(
        children: [
          RiderPlainDrawing.calendar.picture(50),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.supportNoRidesYet,
                  style: SupportHome.text(
                    15,
                    weight: FontWeight.w500,
                    color: RiderLook.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.supportRidesAppearHere,
                  style: RiderRow.subtitleStyle,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// One ride to choose: a white row, as today without an arrow.
class _SelectRideRow extends StatelessWidget {
  const _SelectRideRow({required this.ride, required this.onTap});

  final SupportRide ride;
  final VoidCallback onTap;

  /// From this text size the price stands under the words, or the words
  /// have no room beside it.
  static const _largeFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeFrom;
    final price = Text(
      // rider-u230: a cancelled ride reads as on the other Support
      // screens (its fee, not the full fare).
      ride.cancelled
          ? ride.priceLabel
          : ride.failed
          ? context.l10n.supportFailed
          // rider-r5-48 + price format (owner 2026-11-14): to the öre.
          : formatMajor(ride.price, ride.currency),
      style: SupportHome.text(
        14,
        weight: FontWeight.w500,
        color: RiderLook.ink,
      ),
    );
    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: RiderLook.side),
        padding: const EdgeInsets.symmetric(vertical: 8),
        constraints: const BoxConstraints(minHeight: 62),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: RiderLineRow.line)),
        ),
        child: Row(
          children: [
            if (ride.failed || ride.cancelled)
              const Icon(
                Icons.no_crash_outlined,
                color: Color(0xFF35383F),
                size: 74 / 3,
              )
            else
              SvgPicture.asset(
                RiderLineIcon.helpRide.asset,
                width: 74 / 3,
                height: 74 / 3,
                excludeFromSemantics: true,
              ),
            const SizedBox(width: 46 / 3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ride.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SupportHome.text(
                      16,
                      color: RiderLook.ink,
                      letterSpacing: -0.2,
                    ),
                  ),
                  Text(ride.whenLabel, style: RiderRow.subtitleStyle),
                  if (large) price,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 8), price],
          ],
        ),
      ),
    );
  }
}
