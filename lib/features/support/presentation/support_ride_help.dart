part of 'support.dart';

/// The approved look of "How can we help you?" and "Select ride": the blue
/// top, blue Exit, the drawings and the grey card. The rows, their order and
/// what a tap does stay in support.dart.
class _RideHelpPage extends StatelessWidget {
  const _RideHelpPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: RiderBlueTop(
      // The list ends under the title, never at the clock.
      coverStatusBar: false,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 3B job 3: back, exit and title keep at most a third of a
            // small phone at the largest text; the page keeps the rest.
            HeightShare(
              share: 0.35,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: RiderLook.ink,
                          ),
                          tooltip: context.l10n.back,
                        ),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.popUntil(
                                context,
                                AppRoutes.isHomeRoute,
                              ),
                              child: Text(
                                context.l10n.supportExit,
                                style: SupportHome.text(
                                  14,
                                  weight: FontWeight.w600,
                                  color: RiderLook.blueText,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Text(
                      title,
                      style: SupportHome.text(
                        28,
                        weight: FontWeight.w700,
                        color: RiderLook.ink,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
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

  @override
  Widget build(BuildContext context) => InkWell(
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
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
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
          ),
        ],
      ),
    ),
  );
}
