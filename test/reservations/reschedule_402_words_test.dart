import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// L-RESCHEDULE-402-WORDS: the server refuses a change of a booked ride
/// paid by card with HTTP 402 (the bank wants to check the card, or the
/// card was declined). Nothing changes and no money moves, but the rider
/// only read "This ride can't be changed right now." The words now name
/// the card and say the ride stays as booked.
void main() {
  const check = ApiError(
    code: 'conflict',
    message: '',
    statusCode: 402,
    reason: 'payment_action_required',
    details: ['paymentIntentId:pi_test'],
  );
  const declined = ApiError(
    code: 'conflict',
    message: '',
    statusCode: 402,
    reason: 'payment_declined',
  );

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: a 402 on a change names the card', () {
      L10n.use(lang);
      final l = L10n.current;
      final onCheck = reservationErrorMessage(check, ReservationAction.edit);
      expect(onCheck, l.resErrEditCardCheck);
      expect(onCheck, isNot(l.resErrEditRefused));
      final onDecline = reservationErrorMessage(
        declined,
        ReservationAction.edit,
      );
      expect(onDecline, l.resErrEditCardDeclined);
      expect(onDecline, isNot(l.resErrEditRefused));
    });

    // L-402-WALLET-WORDS: the third 402 of a change, an Apple Pay / Google
    // Pay ride without a saved agreement (contract 0.18.245 errorTexts
    // wallet_no_higher_price), says so with its wallet's name.
    for (final (paidWith, wallet) in [
      ('apple', 'Apple Pay'),
      ('google_pay', 'Google Pay'),
    ]) {
      test('$lang: a 402 wallet_no_higher_price on a change names $wallet', () {
        L10n.use(lang);
        const noHigher = ApiError(
          code: 'conflict',
          message: '',
          statusCode: 402,
          reason: 'wallet_no_higher_price',
        );
        final said = reservationErrorMessage(
          noHigher,
          ReservationAction.edit,
          paidWith: paidWith,
        );
        expect(said, L10n.current.walletNoHigherPrice(wallet));
        expect(said, isNot(L10n.current.resErrEditRefused));
      });
    }

    test('$lang: other refusals of a change keep their words', () {
      L10n.use(lang);
      const other = ApiError(code: 'conflict', message: '', statusCode: 409);
      expect(
        reservationErrorMessage(other, ReservationAction.edit),
        L10n.current.resErrEditRefused,
      );
    });
  }

  tearDownAll(() => L10n.use('en'));
}
