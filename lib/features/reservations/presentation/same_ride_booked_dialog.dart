import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// What the rider chose in [SameRideBookedDialog].
enum SameRideBookedChoice { viewBooked, oneMore }

/// L-LATER-DOUBLE (contract 0.18.247 bookLater.sameBooked; owner's look,
/// leading 06:34: the same popup as the price popup): the same later ride
/// was booked again within 2 minutes and the server answered with the ride
/// already booked. The contract's line, then "View booked ride"
/// (highlighted) and "Book one more car" (plain) with its note. The ✕, a
/// tap outside or back closes it: nothing more is booked.
class SameRideBookedDialog extends StatelessWidget {
  const SameRideBookedDialog({super.key, required this.same});

  final SameRideBookedException same;

  static Future<SameRideBookedChoice?> show(
    BuildContext context,
    SameRideBookedException same,
  ) => showDialog<SameRideBookedChoice>(
    context: context,
    barrierColor: const Color(0x80000000),
    builder: (_) => SameRideBookedDialog(same: same),
  );

  /// The contract's line in the app language: with the booked day and
  /// time, or without when the answer had no time.
  static String line(SameRideBookedException same) {
    final l10n = L10n.current;
    if (!same.hasTime) return l10n.laterSameBookedLineNoTime;
    final at = same.ride.pickupWallTime;
    return l10n.laterSameBookedLine(
      ReservationFormat.weekdayDate(at),
      ReservationFormat.time(at),
    );
  }

  @override
  Widget build(BuildContext context) {
    const ink = PriceUpdatedDialog.ink;
    const card = PriceUpdatedDialog.card;
    const grey = PriceUpdatedDialog.grey;
    final l10n = context.l10n;
    TextStyle text(double size, FontWeight weight, Color color) => moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: 1.35,
    );
    const buttonShape = StadiumBorder();
    return Dialog(
      key: const ValueKey('later-same-booked'),
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PriceUpdatedDialog.radius),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(PriceUpdatedDialog.radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 40,
              offset: Offset(0, 16),
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 24),
                    child: Text(
                      line(same),
                      key: const ValueKey('later-same-booked-line'),
                      style: text(17, FontWeight.w600, ink),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ButtonMinHeight(
                    width: double.infinity,
                    height: 52,
                    child: TextButton(
                      key: const ValueKey('later-same-booked-view'),
                      style: TextButton.styleFrom(
                        backgroundColor: ink,
                        foregroundColor: card,
                        overlayColor: card,
                        shape: buttonShape,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () => Navigator.pop(
                        context,
                        SameRideBookedChoice.viewBooked,
                      ),
                      child: Text(
                        l10n.laterSameBookedView,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text(15.5, FontWeight.w600, card),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ButtonMinHeight(
                    width: double.infinity,
                    height: 52,
                    child: TextButton(
                      key: const ValueKey('later-same-booked-one-more'),
                      style: TextButton.styleFrom(
                        foregroundColor: ink,
                        shape: buttonShape,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: () =>
                          Navigator.pop(context, SameRideBookedChoice.oneMore),
                      child: Text(
                        l10n.laterSameBookedOneMore,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text(15.5, FontWeight.w500, ink),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.laterSameBookedOneMoreNote,
                    key: const ValueKey('later-same-booked-note'),
                    textAlign: TextAlign.center,
                    style: text(13, FontWeight.w400, grey),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: Semantics(
                button: true,
                label: l10n.priceUpdatedClose,
                excludeSemantics: true,
                child: IconButton(
                  key: const ValueKey('later-same-booked-close'),
                  tooltip: l10n.priceUpdatedClose,
                  icon: const Icon(Icons.close_rounded, size: 22, color: ink),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
