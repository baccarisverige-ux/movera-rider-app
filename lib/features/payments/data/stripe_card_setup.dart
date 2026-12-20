import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/app/di.dart';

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

/// Reports an unexpected (non-Stripe) card-setup error. Gets only the
/// error's runtime type: never its message, the key, the client secret or
/// card data.
typedef CardSetupErrorReport = void Function(Type errorType);

/// What the crash reporter records for an unexpected card-setup error: the
/// type name only (L-RIDER-CARD-COULDNOTSTART).
class CardSetupUnexpectedError implements Exception {
  const CardSetupUnexpectedError(this.errorType);
  final Type errorType;

  @override
  String toString() => 'CardSetupUnexpectedError($errorType)';
}

void _reportToCrashReporter(Type errorType) {
  AppScope.instance.crashes.record(
    CardSetupUnexpectedError(errorType),
    StackTrace.empty,
    operation: 'payments.card_setup',
  );
}

/// Runs one card-setup [step]. Any non-Stripe error still ends as
/// [CardSetupCouldNotStart] (no UI change), but is no longer swallowed: its
/// runtime type goes to [report] (default: the app's crash reporter).
Future<CardSetupResult> guardCardSetupStep(
  Future<CardSetupResult> Function() step, {
  CardSetupErrorReport? report,
}) async {
  try {
    return await step();
  } catch (e) {
    try {
      (report ?? _reportToCrashReporter)(e.runtimeType);
    } catch (_) {
      // Reporting must never change the rider's result.
    }
    return const CardSetupCouldNotStart();
  }
}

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
  final start = await guardCardSetupStep(() async {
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
    return const CardSetupAdded(''); // marker: the key is ready
  });
  if (start is CardSetupCouldNotStart) return start;
  return guardCardSetupStep(() async {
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
    }
  });
}
