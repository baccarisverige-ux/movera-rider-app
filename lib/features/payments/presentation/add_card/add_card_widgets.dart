import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';

const Color addInk = Color(0xFF111111);
const Color addGrey = Color(0xFF6E6E73);
const Color addLine = Color(0xFFE5E5EA);
const Color addRed = Color(0xFFD92D20);

/// Job 15 (owner 2026-12-22, picture job-15-approved.png): "No money is taken
/// (0 kr)" / "We only check your card." in a light grey box with a small
/// shield, under the card field of Add card.
class NoMoneyTakenBox extends StatelessWidget {
  const NoMoneyTakenBox({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const AppIconAsset(
              AppAssets.solarShieldCheck,
              size: 20,
              color: addInk,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.cardCheckNoMoney,
                  style: paymentText(15.5, weight: FontWeight.w500),
                ),
                const SizedBox(height: 1),
                Text(
                  l10n.cardCheckOnlyCard,
                  style: paymentText(13.5, color: addGrey),
                ),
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
/// a 30×30 tile, a title, a grey (or red) line and the arrow.
class AddMethodRow extends StatelessWidget {
  const AddMethodRow({
    super.key,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleColor = addGrey,
    this.divider = true,
    this.minHeight = 63,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Color subtitleColor;
  final VoidCallback onTap;
  final bool divider;

  /// 63 pt + the line = the 64 pt rows; the Add card pop-up uses 56.
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final line = subtitle;
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Row(
                children: [
                  leading,
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: paymentText(15)),
                        if (line != null)
                          Text(
                            line,
                            style: paymentText(12, color: subtitleColor),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: addInk,
                  ),
                ],
              ),
            ),
          ),
          if (divider)
            const Padding(
              padding: EdgeInsets.only(left: 66),
              child: Divider(height: 1, thickness: 1, color: addLine),
            ),
        ],
      ),
    );
  }
}

/// The generic card tile of "Credit or debit card" / "International card".
class CardIconTile extends StatelessWidget {
  const CardIconTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F1F3),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(Icons.credit_card_rounded, size: 20, color: addInk),
    );
  }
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
