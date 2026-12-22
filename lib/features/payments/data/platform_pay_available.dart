import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/features/payments/data/stripe_settings.dart';

/// Apple Pay merchant id (the same as the fee payment sheet's).
const platformPayMerchantIdentifier = 'merchant.com.movera.rider';

/// W3 (Fable M2, contract walletAgreement.publishableKey): only a PUBLIC
/// Stripe key is ever taken: `pk_test_…` or `pk_live_…`.
bool isUsablePublishableKey(String? key) =>
    key != null &&
    RegExp(r'^pk_(test|live)_[A-Za-z0-9]+$').hasMatch(key.trim());

/// W3: sets Stripe up with the zone's [publishableKey] (from GET
/// /rider/wallet-agreement) and asks whether Apple Pay / Google Pay is set
/// up on this phone. No usable key, or any error: false (the row is hidden).
/// Kept apart from the deferred sheet so asking never loads it.
Future<bool> platformPayAvailableWithKey(String? publishableKey) async {
  if (!isUsablePublishableKey(publishableKey)) return false;
  try {
    await applyStripeSettings(
      publishableKey!.trim(),
      merchantIdentifier: platformPayMerchantIdentifier,
    );
    return await Stripe.instance.isPlatformPaySupported();
  } catch (_) {
    return false;
  }
}
