import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:movera_rider/features/payments/data/stripe_settings.dart';
import 'package:movera_rider/core/api/api_client.dart';

/// The result of a bank check (3-D Secure) on a card payment the server has
/// already confirmed. No texts here: each caller maps it to its own words.
sealed class CardActionResult {
  const CardActionResult();
}

/// The bank accepted: the caller repeats its call with the paymentIntentId.
class CardActionSucceeded extends CardActionResult {
  const CardActionSucceeded();
}

/// The bank or the card refused; [declineCode] / [message] when Stripe
/// gives them.
class CardActionFailed extends CardActionResult {
  const CardActionFailed({this.declineCode, this.message});
  final String? declineCode;
  final String? message;
}

/// The rider closed the bank's check.
class CardActionCancelledByRider extends CardActionResult {
  const CardActionCancelledByRider();
}

/// The check could not start: the intent could not be read, no Stripe key,
/// no Stripe on this platform, or an unexpected error.
class CardActionCouldNotStart extends CardActionResult {
  const CardActionCouldNotStart({this.error});
  final Object? error;
}

/// Finishes the bank check of one card PaymentIntent the server answered
/// with 402 payment_action_required (contract cardPayments 3-D Secure; v0.18.228
/// debtWallet.payNow). Generic: input is the paymentIntentId only (P3 Pay now;
/// P2b ride booking and method switch reuse it).
abstract interface class CardActionConfirmer {
  Future<CardActionResult> confirm(String paymentIntentId);
}

/// Runs the card's next action for [clientSecret] ([publishableKey] when the
/// server sent one). The real one is [stripeNextAction]; tests pass a fake.
typedef CardNextAction =
    Future<CardActionResult> Function(
      String clientSecret,
      String? publishableKey,
    );

/// GET /rider/cards/intents/{paymentIntentId} (CardPaymentIntentSecret:
/// paymentIntentId, clientSecret, status; publishableKey when the server
/// sends it) -> the card's next action (Stripe handleNextAction; the intent is
/// already confirmed by the server, so no PaymentSheet).
class StripeCardActionConfirmer implements CardActionConfirmer {
  StripeCardActionConfirmer({
    required ApiClient api,
    CardNextAction? nextAction,
  }) : _api = api,
       _nextAction = nextAction ?? stripeNextAction;

  final ApiClient _api;
  final CardNextAction _nextAction;

  static const path = '/api/v1/rider/cards/intents';

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    final id = paymentIntentId.trim();
    if (id.isEmpty) return const CardActionCouldNotStart();
    final Map<String, dynamic> intent;
    try {
      intent = await _api.get('$path/${Uri.encodeComponent(id)}');
    } catch (error) {
      return CardActionCouldNotStart(error: error);
    }
    final secret = intent['clientSecret'];
    if (secret is! String || secret.isEmpty) {
      return const CardActionCouldNotStart();
    }
    if (intent['status'] == 'succeeded') return const CardActionSucceeded();
    final key = intent['publishableKey'];
    try {
      return await _nextAction(
        secret,
        key is String && key.isNotEmpty ? key : null,
      );
    } catch (error) {
      return CardActionCouldNotStart(error: error);
    }
  }
}

/// The real next action. A publishable key from the server is used; without
/// one, a key already set in this app run (the fee sheet sets it); with none,
/// the check cannot start.
Future<CardActionResult> stripeNextAction(
  String clientSecret,
  String? publishableKey,
) async {
  if (publishableKey != null) {
    if (!publishableKey.startsWith('pk_test_') &&
        !publishableKey.startsWith('pk_live_')) {
      return const CardActionCouldNotStart();
    }
    await applyStripeSettings(publishableKey);
  } else {
    try {
      if (Stripe.publishableKey.isEmpty) return const CardActionCouldNotStart();
    } catch (error) {
      return CardActionCouldNotStart(error: error);
    }
  }
  try {
    final intent = await Stripe.instance.handleNextAction(
      clientSecret,
      returnURL: stripeReturnUrl,
    );
    return switch (intent.status) {
      PaymentIntentsStatus.Succeeded ||
      PaymentIntentsStatus.RequiresCapture ||
      PaymentIntentsStatus.Processing => const CardActionSucceeded(),
      PaymentIntentsStatus.Canceled => const CardActionCancelledByRider(),
      _ => const CardActionFailed(),
    };
  } on StripeException catch (e) {
    if (e.error.code == FailureCode.Canceled) {
      return const CardActionCancelledByRider();
    }
    return CardActionFailed(
      declineCode: e.error.declineCode,
      message: e.error.message,
    );
  }
}
