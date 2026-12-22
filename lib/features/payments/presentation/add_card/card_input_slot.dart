import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

/// Builds the card field of Add card. [onComplete] gets only whether the
/// card is complete; nothing else of the card ever leaves the field.
typedef CardInputBuilder =
    Widget Function(BuildContext context, ValueChanged<bool> onComplete);

/// The height Stripe's own form takes on [platform] (its defaults; the
/// test stand-in uses the same frame).
double cardInputHeight(TargetPlatform platform) =>
    platform == TargetPlatform.iOS
    ? kCardFormFieldDefaultIOSHeight
    : kCardFormFieldDefaultAndroidHeight;

/// Payment screens D-3: Stripe's own native card form (number, MM/YY, CVC;
/// Stripe draws the brand icons). The number is typed into Stripe's view and
/// read only by Stripe's confirmSetupIntent; this app reads only
/// `details.complete` (dangerouslyGetFullCardDetails stays false, the
/// package default). No postal code (picture v2, job 15): on Android by
/// [CardFormField.enablePostalCode]; on iOS that setting does nothing, there
/// our copy packages/stripe_ios asks for it only for US, GB and CA.
Widget stripeCardInput(BuildContext context, ValueChanged<bool> onComplete) {
  return CardFormField(
    key: const ValueKey('stripe-card-field'),
    enablePostalCode: false,
    style: CardFormStyle(
      backgroundColor: Colors.white,
      borderColor: const Color(0xFFD1D1D6),
      borderWidth: 1,
      borderRadius: 14,
      textColor: const Color(0xFF111111),
      placeholderColor: const Color(0xFF8E8E93),
      fontSize: 17,
    ),
    onCardChanged: (details) => onComplete(details?.complete ?? false),
  );
}
