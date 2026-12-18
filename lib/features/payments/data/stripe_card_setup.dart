import 'package:flutter_stripe/flutter_stripe.dart';

/// The result of Stripe's card check (SetupIntent, 0 kr) on the Add card
/// page. No texts here: the page maps it to its own words.
sealed class CardSetupResult {
  const CardSetupResult();
}

/// Stripe checked the card (the bank check included) and answers its
/// `pm_…` id; the card number stayed inside Stripe's own field.
class CardSetupAdded extends CardSetupResult {
  const CardSetupAdded(this.paymentMethodId);
  final String paymentMethodId;

  @override
  String toString() => 'CardSetupAdded';
}

/// The bank or Stripe refused the card.
class CardSetupFailed extends CardSetupResult {
  const CardSetupFailed({this.declineCode});
  final String? declineCode;
}

/// The rider closed the bank's check.
class CardSetupCancelled extends CardSetupResult {
  const CardSetupCancelled();
}

/// The check could not start (no or a wrong key, no Stripe here).
class CardSetupCouldNotStart extends CardSetupResult {
  const CardSetupCouldNotStart();
}

/// Confirms the SetupIntent [clientSecret] with the card typed into Stripe's
/// own field ([publishableKey] from the setup-intent answer). The real one is
/// [stripeConfirmCardSetup]; tests pass a fake.
typedef CardSetupConfirm =
    Future<CardSetupResult> Function(
      String clientSecret,
      String? publishableKey,
    );

/// Payment screens D-3: Stripe's own `confirmSetupIntent` with the card of
/// the CardFormField on screen (the number is read by Stripe's native view,
/// never by Movera code). Stripe runs the bank check (3-D Secure) itself.
///
/// The key is set the same way as the fee sheet (StripeFeePaymentSheet):
/// `Stripe.publishableKey` + `applySettings()`; only a `pk_test_` / `pk_live_`
/// key from the server; the merchant identifier is never changed here.
/// Integration: one shared Stripe-key helper with P3's card_action_confirmer
/// at the rebase.
Future<CardSetupResult> stripeConfirmCardSetup(
  String clientSecret,
  String? publishableKey,
) async {
  try {
    if (publishableKey != null) {
      if (!publishableKey.startsWith('pk_test_') &&
          !publishableKey.startsWith('pk_live_')) {
        return const CardSetupCouldNotStart();
      }
      Stripe.publishableKey = publishableKey;
      await Stripe.instance.applySettings();
    } else if (Stripe.publishableKey.isEmpty) {
      return const CardSetupCouldNotStart();
    }
  } catch (_) {
    return const CardSetupCouldNotStart();
  }
  try {
    final intent = await Stripe.instance.confirmSetupIntent(
      paymentIntentClientSecret: clientSecret,
      params: const PaymentMethodParams.card(
        paymentMethodData: PaymentMethodData(),
      ),
    );
    final id = intent.paymentMethodId;
    if (intent.status.toLowerCase() == 'succeeded' && id.startsWith('pm_')) {
      return CardSetupAdded(id);
    }
    return const CardSetupFailed();
  } on StripeException catch (e) {
    if (e.error.code == FailureCode.Canceled) {
      return const CardSetupCancelled();
    }
    return CardSetupFailed(declineCode: e.error.declineCode);
  } catch (_) {
    return const CardSetupCouldNotStart();
  }
}
