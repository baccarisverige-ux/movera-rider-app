import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

const Color addInk = RiderLook.ink;
const Color addGrey = RiderLook.muted;
const Color addLine = RiderLook.cardLine;
const Color addRed = Color(0xFFD92D20);

/// "No money is taken (0 kr)" / "We only check your card." with his own navy
/// shield, straight on the page (owner 2027-01-02: no grey box), under the
/// card field of Add card (job 15).
class NoMoneyTakenBox extends StatelessWidget {
  const NoMoneyTakenBox({super.key});

  static const shield = 'assets/images/card_shield.png';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(34 / 3, 12, 34 / 3, 9),
      child: Row(
        children: [
          const SizedBox(
            width: 30,
            child: Center(
              child: Image(
                image: AssetImage(shield),
                width: 23,
                height: 85 / 3,
                excludeFromSemantics: true,
              ),
            ),
          ),
          const SizedBox(width: 34 / 3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.cardCheckNoMoney, style: RiderRow.titleStyle),
                const SizedBox(height: 1),
                Text(l10n.cardCheckOnlyCard, style: RiderRow.subtitleStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Payment screens D-3: the back arrow and the centred title of Add Payment
/// Method and Add card (pictures 1n / v2).
class AddPageHeader extends StatelessWidget {
  const AddPageHeader({super.key, required this.title, required this.backKey});

  final String title;
  final String backKey;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: IconButton(
                key: ValueKey(backKey),
                tooltip: context.l10n.back,
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  size: 26,
                  color: addInk,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 56),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: paymentText(16.5, weight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of Add Payment Method / the Add card pop-up / Your cards:
/// a 30×30 tile, a title, a grey (or red) line and the arrow. It stands in a
/// [RiderRowCard].
class AddMethodRow extends StatelessWidget {
  const AddMethodRow({
    super.key,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleColor = addGrey,
    this.minHeight = 148 / 3,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Color subtitleColor;
  final VoidCallback onTap;

  /// The Add card pop-up uses 56.
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final line = subtitle;
    return RiderFreeRow(
      leading: leading,
      minHeight: minHeight,
      onTap: onTap,
      trailing: const RiderChevron(),
      children: [
        Text(title, style: RiderRow.titleStyle),
        if (line != null)
          Text(
            line,
            style: RiderRow.subtitleStyle.copyWith(color: subtitleColor),
          ),
      ],
    );
  }
}

/// The card drawing of "Credit or debit card" / "International card".
class CardIconTile extends StatelessWidget {
  const CardIconTile({super.key});

  @override
  Widget build(BuildContext context) =>
      const RiderStickerIcon(RiderSticker.cardFine, size: 30);
}

/// "Powered by Stripe" (Add Payment Method and Add card). The official badge
/// file comes from Stripe's own brand page (brandMarkFiles
/// 'powered_by_stripe' + its README row); until then its words as text in
/// the same outlined box (Fable D-3 Q3).
class PoweredByStripeBadge extends StatelessWidget {
  const PoweredByStripeBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final mark = brandMarkImage(
      'powered_by_stripe',
      // The picture's badge: 25 pt high (150 × 34 file).
      height: 25,
      key: const ValueKey('stripe-badge-mark'),
    );
    if (mark != null) return mark;
    return Container(
      key: const ValueKey('stripe-badge-text'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: addInk),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        context.l10n.poweredByStripe,
        style: paymentText(12.5, weight: FontWeight.w500),
      ),
    );
  }
}
