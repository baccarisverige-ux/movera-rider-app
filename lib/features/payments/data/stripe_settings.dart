import 'package:flutter_stripe/flutter_stripe.dart';

/// How a bank app brings the rider back into Movera on an iPhone. The scheme
/// is registered in ios/Runner/Info.plist. On Android Stripe's own library
/// registers and uses its own address; nothing here changes that.
///
/// Two addresses exist: Stripe's plugin builds `movera-rider://safepay` from
/// [stripeReturnScheme] by itself for every confirm (Add card); the bank
/// check of a payment and the fee sheet are given [stripeReturnUrl].
const stripeReturnScheme = 'movera-rider';
const stripeReturnUrl = '$stripeReturnScheme://stripe-redirect';

/// The only place that sets Stripe up (tool/tests/test_bank_return_address.py
/// goes red on another one), so no payment runs without the way back.
/// Callers check [publishableKey] first; without a [merchantIdentifier] the
/// one already set stays.
Future<void> applyStripeSettings(
  String publishableKey, {
  String? merchantIdentifier,
}) async {
  Stripe.publishableKey = publishableKey;
  if (merchantIdentifier != null) {
    Stripe.merchantIdentifier = merchantIdentifier;
  }
  Stripe.urlScheme = stripeReturnScheme;
  await Stripe.instance.applySettings();
}
