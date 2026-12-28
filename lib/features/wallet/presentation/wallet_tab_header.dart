import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';

/// Wave 2 (e, pictures e-wallet-1..3 and e-payments-tab): the big heading
/// and grey line on top of the Wallet tab ("Your wallet") and the Payments
/// tab ("How would you like to pay?").
class WalletTabHeader extends StatelessWidget {
  const WalletTabHeader({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          key: const ValueKey('wallet-tab-title'),
          style: moveraFont(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            letterSpacing: -.35,
            color: RiderLook.ink,
          ),
        ),
      ),
      const SizedBox(height: 1),
      Text(
        subtitle,
        key: const ValueKey('wallet-tab-subtitle'),
        style: RiderRow.subtitleStyle,
      ),
    ],
  );
}

/// Wave 2 (e): "MOVERA BALANCE" / "VOUCHERS" small spaced capitals.
class WalletTabSectionLabel extends StatelessWidget {
  const WalletTabSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: paymentText(
      11.5,
      weight: FontWeight.w600,
      color: RiderLook.heading,
    ).copyWith(letterSpacing: 1.6),
  );
}

/// Wave 2 (e): the Wallet tab's card, grey in the rider look.
class WalletTabCard extends StatelessWidget {
  const WalletTabCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('wallet-tab-card'),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
    decoration: BoxDecoration(
      color: RiderCardGround.of(context),
      borderRadius: BorderRadius.circular(RiderLook.cardRadius),
    ),
    foregroundDecoration: RiderCardGround.lineOf(context, RiderLook.cardRadius),
    child: child,
  );
}

/// Wave 2 (e): the lock line at the bottom of both tabs.
class WalletProtectedLine extends StatelessWidget {
  const WalletProtectedLine({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const RiderSmallMark.sticker(RiderSticker.lock, box: 15, size: 27),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: paymentText(
            12,
            weight: FontWeight.w500,
            color: RiderLook.muted,
          ),
        ),
      ),
    ],
  );
}
