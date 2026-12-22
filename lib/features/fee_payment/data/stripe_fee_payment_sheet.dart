import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/features/fee_payment/application/fee_card_payer.dart';
import 'package:movera_rider/features/payments/data/stripe_settings.dart';

/// The real flutter_stripe PaymentSheet (test or live: the server sends the
/// publishable key of its mode, pk_test_ or pk_live_; FeeCardPayer refuses any
/// other). Card and Apple Pay; Google Pay only when kGooglePayEnabled (default
/// OFF, not approved yet), in its test environment only for a test key.
class StripeFeePaymentSheet implements FeePaymentSheet {
  const StripeFeePaymentSheet();

  /// Apple Pay merchant id (not a secret; the Apple Pay entitlement is a release step).
  static const merchantIdentifier = 'merchant.com.movera.rider';

  @override
  Future<bool> present({
    required String clientSecret,
    required String publishableKey,
    required String countryCode,
    required bool googlePay,
  }) async {
    await applyStripeSettings(
      publishableKey,
      merchantIdentifier: merchantIdentifier,
    );
    await Stripe.instance.initPaymentSheet(
      paymentSheetParameters: SetupPaymentSheetParameters(
        paymentIntentClientSecret: clientSecret,
        merchantDisplayName: 'Movera',
        returnURL: stripeReturnUrl,
        applePay: PaymentSheetApplePay(merchantCountryCode: countryCode),
        googlePay: googlePay
            ? PaymentSheetGooglePay(
                merchantCountryCode: countryCode,
                testEnv: stripeGooglePayTestEnv(publishableKey),
              )
            : null,
      ),
    );
    try {
      await Stripe.instance.presentPaymentSheet();
      return true;
    } on StripeException catch (e) {
      if (e.error.code == FailureCode.Canceled) return false;
      rethrow;
    }
  }
}
