import 'package:flutter/material.dart';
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
          style: paymentText(20, weight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        key: const ValueKey('wallet-tab-subtitle'),
        style: paymentText(
          12.5,
          weight: FontWeight.w500,
          color: const Color(0xFF6E6E73),
        ),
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
      color: const Color(0xFF5C656C),
    ).copyWith(letterSpacing: 1.6),
  );
}

/// Wave 2 (e): the white rounded card with a thin grey border.
class WalletTabCard extends StatelessWidget {
  const WalletTabCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('wallet-tab-card'),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE5E5EA)),
    ),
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
      const Icon(Icons.lock_rounded, size: 15, color: Color(0xFFD32F2F)),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: paymentText(
            12,
            weight: FontWeight.w500,
            color: const Color(0xFF6E6E73),
          ),
        ),
      ),
    ],
  );
}
