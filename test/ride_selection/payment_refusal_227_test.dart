import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/application/payment_refusal.dart';

/// v0.18.227 step A BUSINESS-ALL-METHODS: an older server (before 0.18.227)
/// still answers 400 business_profile_card_only to a Business ride paid in
/// the car. The app shows the payment-method-refused box and the payment
/// choice (no crash) and does not pick Pay in car again for the rider (no
/// loop). The v0.18.10 reasons keep their behaviour.
void main() {
  test('business_profile_card_only opens the payment choice', () {
    expect(
      PaymentRefusal.opensPaymentChoice('business_profile_card_only'),
      isTrue,
    );
    expect(
      PaymentRefusal.choosesPayInCar('business_profile_card_only'),
      isFalse,
    );
  });

  test('the v0.18.10 payment reasons are unchanged', () {
    for (final reason in [
      'payment_method_off',
      'payment_method_coming_soon',
      'payment_method_not_available',
    ]) {
      expect(PaymentRefusal.opensPaymentChoice(reason), isTrue, reason: reason);
      expect(PaymentRefusal.choosesPayInCar(reason), isTrue, reason: reason);
    }
  });

  test('other refusals keep their own handling', () {
    for (final reason in [
      'rider_debt_above_max',
      'account_suspended',
      'payment_declined',
      'quote_expired',
    ]) {
      expect(
        PaymentRefusal.opensPaymentChoice(reason),
        isFalse,
        reason: reason,
      );
    }
  });
}
