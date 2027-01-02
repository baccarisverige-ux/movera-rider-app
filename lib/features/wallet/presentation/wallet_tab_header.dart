import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';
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
            fontSize: 20,
            height: 26 / 20,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: RiderLook.ink,
          ),
        ),
      ),
      const SizedBox(height: 1),
      Text(
        subtitle,
        key: const ValueKey('wallet-tab-subtitle'),
        style: RiderCalmLook.subtitle,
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
    ).copyWith(letterSpacing: 1.3),
  );
}
