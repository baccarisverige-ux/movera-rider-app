import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// PROMOTIONS a4 (plan/PROMOTIONS-STEPS-S2.md P3): ONE line under the price
/// when the typed voucher saves less than an enrolled promotion
/// (`Quote.betterOfferHint`). Not mounted on Choose a ride yet (b6).
class BetterOfferHintLine extends StatelessWidget {
  const BetterOfferHintLine({
    super.key,
    required this.enabled,
    required this.show,
  });

  /// Setting `promotions.enabled` of the rider's country (default OFF).
  final bool enabled;

  /// The quote's `betterOfferHint`.
  final bool show;

  @override
  Widget build(BuildContext context) {
    if (!enabled || !show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        context.l10n.promoBetterOfferHint,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
