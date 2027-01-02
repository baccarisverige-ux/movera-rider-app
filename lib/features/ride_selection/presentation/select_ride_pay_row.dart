import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/movera_credit_tile.dart';
import 'package:movera_rider/features/payments/presentation/payment_opening_ring.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/ride_selection/application/ride_profile_switcher.dart';
import 'package:movera_rider/shared/rider_look/rider_flat_mark.dart';

/// The logo at the left of the pay row.
sealed class PayRowLogo {
  const PayRowLogo();
}

/// Pay in car: the green cash icon (picture 6a).
class PayRowPayInCar extends PayRowLogo {
  const PayRowPayInCar();
}

/// A brand's official mark or its name tile (6b Visa, 6e Apple Pay), always
/// through [BrandMarkTile].
class PayRowBrand extends PayRowLogo {
  const PayRowBrand(this.brand);

  /// `apple_pay`, `google_pay`, `visa`, `mastercard`, ….
  final String brand;
}

/// The Movera credit tile (6f).
class PayRowCredit extends PayRowLogo {
  const PayRowCredit();
}

/// Payment screens D-7 (owner pictures 6a / 6b / 6e / 6f, Rules
/// mockups/payments-2026-12-15/SPEC.md "Category screen bottom row"): the pay
/// row on Choose a ride. Left to right: the 30 × 30 logo, the method's name
/// with a DOWN arrow over its sub-line, and the Personal / Business chip on
/// the RIGHT. A tap anywhere on the row does [onTap] (the full Payment
/// screen); a tap on the chip switches the profile ([profile]). Layout only: every text and amount comes from the
/// caller, which reads them from the ride.
class SelectRidePayRow extends StatelessWidget {
  const SelectRidePayRow({
    super.key,
    required this.logo,
    required this.name,
    required this.subline,
    required this.onTap,
    required this.nameStyle,
    required this.sublineStyle,
    required this.ink,
    this.chipReload,
    this.profile,
    this.opening = false,
  });

  final PayRowLogo logo;
  final String name;
  final String subline;

  /// Null while a booking is under way (the row is not tappable).
  final VoidCallback? onTap;
  final TextStyle nameStyle;
  final TextStyle sublineStyle;

  /// The arrow's colour (the screen's ink).
  final Color ink;

  /// Makes the chip read the rider's profile again (after the Payment screen
  /// closes).
  final Listenable? chipReload;

  /// The chip switches the profile at once (owner 2026-12-25). Null: a tap
  /// on it does [onTap].
  final RideProfileSwitcher? profile;

  /// The Payment page is on its way: a small ring in the arrow's place.
  final bool opening;

  /// Payment screens D-7 is the pay row. Off, Choose a ride shows the row
  /// before it (pay row C), kept in the screen (Rule 21) as
  /// SelectRideEntryUnfold.pressScale keeps its effect.
  static bool d7 = true;

  /// A phone narrower than this shows the compact chip (icon and arrow).
  static const double compactChipBelow = 340;

  /// Or narrower than this in text points (width ÷ text scale).
  static const double compactChipBelowTextWidth = 260;

  @override
  Widget build(BuildContext context) {
    // Large text (job C7 (e)): the pay row is a control, so above 2.0 its
    // text is held at 2.0. At 3.12 on 320 x 568 it otherwise took two
    // thirds of the screen and covered the chosen ride's minutes. Up to 2.0
    // nothing changes.
    if (MediaQuery.textScalerOf(context).scale(1) > _maxTextScale) {
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: _maxTextScale,
        child: Builder(builder: _row),
      );
    }
    return _row(context);
  }

  /// Never under 2.0 (the rule for text held inside a control).
  static const _maxTextScale = 2.0;

  Widget _row(BuildContext context) {
    // A narrow phone, or text so large that the width left in text points
    // is small (390 pt at 200 %), shows the compact chip: it never clips.
    final width = MediaQuery.sizeOf(context).width;
    final textWidth = width / MediaQuery.textScalerOf(context).scale(1);
    final narrow =
        width < compactChipBelow || textWidth < compactChipBelowTextWidth;
    // The chip shows only while the Business profile is switched on (a
    // "Personal" chip that can switch to nothing would be a dead control).
    final showChip = RideProfileChip.enabled();
    // Large text (job C1, session A 14:35 and 15:58): from text 1.6 (the
    // app's large text) the method's name wraps instead of ending in "…";
    // the line under it keeps one line. Below, as before.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final large = scale >= 1.6;
    // G9 (L-RIDE-CASH-NAME-CUT) below 1.6, D17 (H's proposal, 19:28): the
    // line under the name may take two lines at normal text (the row's 63 pt
    // still hold, "Espèces ou carte au chauffeur" was cut at 375 pt) and all
    // the lines it needs above 1.0; from 1.6 it stays one line as on main.
    final sublineLines = large ? 1 : (scale > 1 ? null : 2);
    return Material(
      // The footer's white starts at the payment line ([_footer]).
      type: MaterialType.transparency,
      child: InkWell(
        key: const ValueKey('select-ride-payment'),
        onTap: onTap,
        // The row before it was 63 pt plus 4 above and below: the footer
        // keeps its 142 pt, so the sheet's stops do not move.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 63),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const SizedBox(width: 2),
                SizedBox(
                  key: const ValueKey('select-ride-pay-logo'),
                  width: 30,
                  height: 30,
                  child: switch (logo) {
                    // New rider design: the flat green note, 32 wide.
                    PayRowPayInCar() => const OverflowBox(
                      maxWidth: 32,
                      maxHeight: 32,
                      child: RiderFlatIcon(RiderFlatMark.cash, scale: 32 / 26),
                    ),
                    PayRowBrand(:final brand) => BrandMarkTile(brand),
                    PayRowCredit() => const MoveraCreditTile(),
                  },
                ),
                // Picture 6a: the texts start at x ≈ 60 (the logo at 18).
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              key: const ValueKey('select-ride-pay-name'),
                              maxLines: large ? null : 1,
                              overflow: large ? null : TextOverflow.ellipsis,
                              style: nameStyle,
                            ),
                          ),
                          const SizedBox(width: 2),
                          if (opening)
                            const PaymentOpeningRing(
                              key: ValueKey('select-ride-pay-opening'),
                              size: 22,
                            )
                          else
                            Icon(
                              Icons.keyboard_arrow_down,
                              key: const ValueKey('select-ride-pay-arrow'),
                              size: 22,
                              color: ink,
                            ),
                        ],
                      ),
                      Text(
                        subline,
                        key: const ValueKey('select-ride-pay-subline'),
                        // Session A (15:58): from 1.6 the line under the
                        // name stays one line; the chosen ride's price
                        // comes first. Below 1.6, G9 (above).
                        maxLines: sublineLines,
                        overflow: sublineLines == null
                            ? null
                            : TextOverflow.ellipsis,
                        style: sublineStyle,
                      ),
                    ],
                  ),
                ),
                if (showChip) ...[
                  const SizedBox(width: 4),
                  RideProfileChip(
                    filledPerson: true,
                    onTap: switch (profile) {
                      final profile? when onTap != null => () => unawaited(
                        profile.touch(),
                      ),
                      _ => onTap,
                    },
                    business: profile?.business,
                    turns: profile?.turns ?? 0,
                    waiting: profile?.waiting ?? false,
                    reload: chipReload,
                    compact: narrow,
                    // Picture 6a's chip size (about 25 pt, thin outline).
                    dense: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
