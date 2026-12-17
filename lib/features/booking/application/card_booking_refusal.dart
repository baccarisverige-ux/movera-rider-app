import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/payment_action_details.dart';

/// What a card / Apple Pay / Google Pay booking does after POST /trips
/// refused it (payment screens D-4a, contract.json#cardPayments.hold).
sealed class CardBookingStep {
  const CardBookingStep();
}

/// The bank check is done: book again once with this PaymentIntent.
class CardBookingRetry extends CardBookingStep {
  const CardBookingRetry(this.paymentIntentId);
  final String paymentIntentId;

  @override
  String toString() => 'CardBookingRetry';
}

/// Declined (or the bank check failed / could not start): the declined
/// sheet with the card the rider chose. Nothing booked, nothing taken.
class CardBookingDeclined extends CardBookingStep {
  const CardBookingDeclined();
}

/// The rider closed the bank's check: back to Choose a ride, no text.
class CardBookingCancelled extends CardBookingStep {
  const CardBookingCancelled();
}

/// 429 card_attempts_blocked: its text; Pay in car if the ride lists it.
class CardBookingBlocked extends CardBookingStep {
  const CardBookingBlocked();
}

/// One booking's card refusals. At most ONE bank check per booking: a second
/// payment_action_required after the repeat is a decline. P3's
/// [CardActionConfirmer] runs the check (called, never copied).
class CardBookingRefusal {
  bool _checked = false;

  /// The step for [error], or null when it is not a card refusal (the
  /// booking's other branches handle it).
  Future<CardBookingStep?> handle(
    Object error,
    CardActionConfirmer confirmer,
  ) async {
    if (error is! ApiError) return null;
    switch (error.detail) {
      case 'card_attempts_blocked':
        return const CardBookingBlocked();
      case 'payment_declined':
        return const CardBookingDeclined();
      case 'payment_action_required':
        final intent = paymentIntentIdOf(error);
        if (_checked || intent == null) return const CardBookingDeclined();
        _checked = true;
        final result = await confirmer.confirm(intent);
        AppLog.info(
          'booking.card_check',
          extra: {'result': result.runtimeType.toString()},
        );
        return switch (result) {
          CardActionSucceeded() => CardBookingRetry(intent),
          CardActionCancelledByRider() => const CardBookingCancelled(),
          CardActionFailed() ||
          CardActionCouldNotStart() => const CardBookingDeclined(),
        };
    }
    return null;
  }
}
