import 'package:movera_rider/features/booking/application/card_booking_refusal.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

/// How a request that may need the bank's check ended ([CardCheckedSend]).
/// A refusal that is not about the card is thrown to the caller.
sealed class CardSendResult<T> {
  const CardSendResult();
}

/// The server did it.
class CardSendDone<T> extends CardSendResult<T> {
  const CardSendDone(this.value);
  final T value;
}

/// Declined by the card or the bank, or a second check was asked for.
class CardSendRefused<T> extends CardSendResult<T> {
  const CardSendRefused();
}

/// The rider closed the bank's check (or the screen went).
class CardSendClosed<T> extends CardSendResult<T> {
  const CardSendClosed();
}

/// The bank's check could not start.
class CardSendCouldNotStart<T> extends CardSendResult<T> {
  const CardSendCouldNotStart();
}

/// 429 card_attempts_blocked.
class CardSendBlocked<T> extends CardSendResult<T> {
  const CardSendBlocked();
}

/// Sends a request that may hold money on a card: on 402
/// payment_action_required the bank's check opens once and the request is
/// sent once more. For any such request (a booking, a raised offer, a dearer
/// route): the price question and the Apple Pay / Google Pay sheet come
/// before it, in the caller. One object per thing the rider does: it opens
/// at most ONE bank check, also over several [send]s.
class CardCheckedSend {
  CardCheckedSend(this.confirmer, {this.beforeCheck, this.isOpen});

  final CardActionConfirmer confirmer;

  /// Runs right before the bank's check opens.
  final Future<void> Function()? beforeCheck;

  /// Whether the screen is still there; if not, nothing is sent after the
  /// check.
  final bool Function()? isOpen;

  final CardBookingRefusal _refusal = CardBookingRefusal();
  bool _checked = false;

  /// The bank's check was done and the request repeated.
  bool get checked => _checked;

  /// [request] is sent; after the bank's check [repeat] with the checked
  /// PaymentIntent id, or [request] itself when no [repeat] is given (the
  /// caller's request then keeps its Idempotency-Key).
  Future<CardSendResult<T>> send<T>(
    Future<T> Function() request, {
    Future<T> Function(String paymentIntentId)? repeat,
  }) async {
    var next = request;
    while (true) {
      try {
        return CardSendDone<T>(await next());
      } catch (error) {
        final step = await _refusal.handle(
          error,
          confirmer,
          beforeCheck: beforeCheck,
        );
        switch (step) {
          case null:
            rethrow;
          case CardBookingRetry(:final paymentIntentId):
            if (!(isOpen?.call() ?? true)) return CardSendClosed<T>();
            _checked = true;
            if (repeat != null) next = () => repeat(paymentIntentId);
          case CardBookingDeclined(:final couldNotStart):
            return couldNotStart
                ? CardSendCouldNotStart<T>()
                : CardSendRefused<T>();
          case CardBookingCancelled():
            return CardSendClosed<T>();
          case CardBookingBlocked():
            return CardSendBlocked<T>();
        }
      }
    }
  }
}
