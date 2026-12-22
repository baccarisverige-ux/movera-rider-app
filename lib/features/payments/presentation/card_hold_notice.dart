import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Fable research M1 (contract.json#cardPayments.holdShown, PSD2 art. 75):
/// "We reserve {amount} on your card. You pay only the final price.", the
/// contract's holdShownTexts in the rider's language, with [hold] written
/// like every other amount in the app ([formatMoney]). Placed directly
/// above a confirm button; the caller decides when (card, Apple Pay or
/// Google Pay, and a server cardHold: see CardHold.shownFor).
class CardHoldNotice extends StatelessWidget {
  const CardHoldNotice({
    super.key,
    required this.hold,
    required this.style,
    this.padding = const EdgeInsets.only(bottom: 10),
    this.textAlign = TextAlign.start,
  });

  final Money hold;
  final TextStyle style;
  final EdgeInsets padding;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    if (hold.amountMinor <= 0) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: SizedBox(
        width: double.infinity,
        child: Text(
          context.l10n.cardHoldShown(formatMoney(hold)),
          key: const ValueKey('card-hold-shown'),
          textAlign: textAlign,
          style: style,
        ),
      ),
    );
  }
}
