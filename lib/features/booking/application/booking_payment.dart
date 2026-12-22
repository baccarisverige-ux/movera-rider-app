import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// How the payment steps of one booking ended. Every other refusal is thrown
/// to the screen, which has its own words for it.
sealed class BookingPaymentResult {
  const BookingPaymentResult();
}

/// The ride is booked.
class BookingPaid extends BookingPaymentResult {
  const BookingPaid(this.rideId);
  final String rideId;
}

/// The rider closed the Apple Pay / Google Pay sheet or the bank's check (or
/// the screen went): nothing is booked and nothing is said.
class BookingPaymentClosed extends BookingPaymentResult {
  const BookingPaymentClosed();
}

/// Declined, or the sheet or the bank's check failed: the declined sheet.
class BookingPaymentDeclined extends BookingPaymentResult {
  const BookingPaymentDeclined();
}

/// 429 card_attempts_blocked: its text; Pay in car if the ride offers it.
class BookingPaymentBlocked extends BookingPaymentResult {
  const BookingPaymentBlocked();
}

/// Apple Pay / Google Pay is not ready here: the payment choice opens (the
/// method is never switched silently).
class BookingWalletNotReady extends BookingPaymentResult {
  const BookingWalletNotReady();
}

/// The payment steps of one booking, the same for Book now and both "Search
/// again" places: the phone's sheet with the ride's price, the POST, the
/// bank's check with its one repeat, and a refused card. One object per
/// booking (at most one bank check).
class BookingPayment {
  BookingPayment({
    required this.booking,
    required this.brand,
    required this.walletReady,
    required this.isMounted,
    this.searching,
    this.sheetOpen,
  });

  final BookingController booking;

  /// The app's payment brand (`cash`, `card:<pm>`, `apple`, `google_pay`).
  final String brand;

  /// F1: whether Apple Pay / Google Pay is ready for this pickup's zone;
  /// asked right before the sheet.
  final Future<bool> Function() walletReady;
  final bool Function() isMounted;

  /// The screen's look before a payment screen opens or a hold is made.
  final Future<void> Function({bool waitForZoom})? searching;

  /// True while the phone's sheet is open.
  final void Function(bool open)? sheetOpen;

  late final CardCheckedSend _card = CardCheckedSend(
    booking.cardActionConfirmer,
    beforeCheck: () async => searching?.call(),
    isOpen: isMounted,
  );

  /// The bank's check was done for this booking.
  bool get bankChecked => _byCard && _card.checked;

  bool get _byCard => CardHold.paysByCard(brand);

  /// Books with [post]. [amount]: the ride's price (never the hold), shown
  /// on the phone's sheet as [sheetLabel].
  Future<BookingPaymentResult> book({
    required Money amount,
    required String sheetLabel,
    required Future<String> Function() post,
  }) async {
    final wallet = walletWireOf(brand);
    // Fable M1: a kept pm_ only for this same booking (amount, currency,
    // younger than the reuse window); otherwise a new sheet.
    if (wallet != null && !booking.walletPaymentMethodFits(wallet, amount)) {
      await searching?.call();
      if (!await walletReady()) {
        booking.clearCardCheck();
        return const BookingWalletNotReady();
      }
      if (!isMounted()) {
        booking.clearCardCheck();
        return const BookingPaymentClosed();
      }
      sheetOpen?.call(true);
      final ({String? paymentMethodId, bool cancelled}) answer;
      try {
        answer = await booking.walletSheet(amount: amount, label: sheetLabel);
      } finally {
        sheetOpen?.call(false);
      }
      final pm = answer.paymentMethodId;
      if (!isMounted() || pm == null) {
        // Closed by the rider: nothing sent, no text, the method
        // unchanged. Failed / not available: D15.
        booking.clearCardCheck();
        return !isMounted() || answer.cancelled
            ? const BookingPaymentClosed()
            : const BookingPaymentDeclined();
      }
      booking.useWalletSheetPaymentMethod(wallet, pm, amount);
    }
    Future<String> send() async {
      // Owner 2026-12-21: a card hold has no screen of its own: the map
      // zooms out as on main, the hold is not delayed.
      if (_byCard) await searching?.call(waitForZoom: false);
      final rideId = await post();
      if (rideId.trim().isEmpty) {
        throw StateError('Booking response did not contain a ride id.');
      }
      return rideId;
    }

    if (!_byCard) return BookingPaid(await send());
    final sent = await _card.send(
      send,
      repeat: (paymentIntentId) {
        booking.useCardCheck(paymentIntentId);
        return send();
      },
    );
    if (sent case CardSendDone(:final value)) return BookingPaid(value);
    // Every way out but the repeat forgets the bank check.
    booking.clearCardCheck();
    if (!isMounted()) return const BookingPaymentClosed();
    return switch (sent) {
      CardSendDone(:final value) => BookingPaid(value),
      CardSendClosed() => const BookingPaymentClosed(),
      CardSendBlocked() => const BookingPaymentBlocked(),
      CardSendRefused() ||
      CardSendCouldNotStart() => const BookingPaymentDeclined(),
    };
  }
}
