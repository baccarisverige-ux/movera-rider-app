import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/domain/offer_method.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';

/// L-OFFER-LOST-BY-METHOD: from contract 0.18.247 the server gives a discount
/// with pay in car and with every card method, so a lost offer is only
/// "because of the method" for the other methods.
void main() {
  bool lost(String? brand, {bool had = true}) =>
      offerLostByMethod(hadDiscount: had, quote: _plain, brand: brand);

  test('pay in car and every card method are never the reason', () {
    for (final brand in [
      'cash',
      'wallet',
      'card:demo',
      'apple',
      'google_pay',
    ]) {
      expect(lost(brand), isFalse, reason: brand);
    }
  });

  test('a method the server gives no discount for is the reason', () {
    for (final brand in ['klarna', 'revolut_pay', 'link']) {
      expect(lost(brand), isTrue, reason: brand);
      expect(lost(brand, had: false), isFalse, reason: brand);
    }
  });

  test('no known method: nothing is said', () => expect(lost(null), isFalse));
}

final _plain = RideQuote(
  id: 'q',
  rideType: 'movera',
  totalMinor: 25000,
  currency: 'SEK',
  expiresAt: DateTime.utc(2030),
);
