part of 'support.dart';

/// The approved look of "How can we help you?" and "Select ride" (owner,
/// 2026-12-24, as Account): the fixed top with the name in the middle and
/// today's Exit; the page slides under it. The approved drawings, the grey card
/// and the rows are as they were; their order and taps stay in support.dart.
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

/// A row with a drawing in the room of the old 24 pt icon.
class _RideHelpRow extends StatelessWidget {
  const _RideHelpRow({
    required this.drawing,
    required this.title,
    required this.onTap,
  });

  final String drawing;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: RiderSmallDrawing(drawing, size: 34, room: 24),
        title: Text(
          title,
          style: SupportHome.text(
            15.5,
            weight: FontWeight.w500,
            color: RiderLook.ink,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: RiderPlain.words,
        ),
      ),
      const Divider(
        height: 1,
        indent: 12,
        endIndent: 12,
        color: RiderLook.line,
      ),
    ],
  );
}

/// "No rides yet" on the grey card.
class _NoRidesCard extends StatelessWidget {
  const _NoRidesCard();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    // 16, and the line the card had.
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: RiderLook.card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 21,
          backgroundColor: Colors.white,
          child: RiderPlainDrawing.calendar.picture(32),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.supportNoRidesYet,
                style: SupportHome.text(
                  15,
                  weight: FontWeight.w600,
                  color: RiderLook.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                context.l10n.supportRidesAppearHere,
                style: SupportHome.text(
                  13,
                  color: RiderPlain.words,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One ride to choose, with the blue car.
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
        weight: FontWeight.w600,
        color: RiderLook.ink,
      ),
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: RiderLook.card,
              child: ride.failed || ride.cancelled
                  ? const Icon(Icons.no_crash_outlined, color: RiderLook.ink)
                  : RiderPlainDrawing.car.picture(32),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ride.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SupportHome.text(
                      14.5,
                      weight: FontWeight.w600,
                      color: RiderLook.ink,
                    ),
                  ),
                  Text(
                    ride.whenLabel,
                    style: SupportHome.text(12.5, color: RiderPlain.words),
                  ),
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
