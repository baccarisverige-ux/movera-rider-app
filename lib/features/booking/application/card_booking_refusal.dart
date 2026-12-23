import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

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
  const CardBookingDeclined({this.couldNotStart = false});

  /// The bank's check could not start (the same sheet for a booking).
  final bool couldNotStart;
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
    CardActionConfirmer confirmer, {
    Future<void> Function()? beforeCheck,
  }) async {
    if (error is! ApiError) return null;
    switch (error.detail) {
      case 'card_attempts_blocked':
        return const CardBookingBlocked();
      case 'payment_declined':
        return const CardBookingDeclined();
      case 'payment_action_required':
        final intent = _paymentIntentIdOf(error);
        // Missing or not a pi_ id: the declined sheet, never a crash.
        if (_checked || intent == null || !_paymentIntent.hasMatch(intent)) {
          return const CardBookingDeclined();
        }
        _checked = true;
        // Owner 2026-12-21: a bank check screen shows only after the map
        // has zoomed out (Set pickup); the hold itself never waited.
        if (beforeCheck != null) await beforeCheck();
        final result = await confirmer.confirm(intent);
        AppLog.info(
          'booking.card_check',
          extra: {'result': result.runtimeType.toString()},
        );
        return switch (result) {
          CardActionSucceeded() => CardBookingRetry(intent),
          CardActionCancelledByRider() => const CardBookingCancelled(),
          CardActionFailed() => const CardBookingDeclined(),
          CardActionCouldNotStart() => const CardBookingDeclined(
            couldNotStart: true,
          ),
        };
    }
    return null;
  }
}

/// D-4a: the shape of a PaymentIntent id; anything else is never confirmed.
final _paymentIntent = RegExp(r'^pi_[A-Za-z0-9_]{1,120}$');

/// D-4a (contract.json#cardPayments.hold): a 402 `payment_action_required`
/// names the bank check only in its details, `["paymentIntentId:<id>"]`
/// (never the client secret): the id, trimmed, or null when absent or
/// empty. Never logged. Same name and behaviour as P3's planned shared
/// helper in card_action_confirmer.dart; it moves there at the rebase on
/// #810 (Fable P2 / P3 agreement 2026-12-17).
String? _paymentIntentIdOf(ApiError error) {
  for (final line in error.details ?? const <String>[]) {
    if (!line.startsWith('paymentIntentId:')) continue;
    final id = line.substring('paymentIntentId:'.length).trim();
    return id.isEmpty ? null : id;
  }
  return null;
}
