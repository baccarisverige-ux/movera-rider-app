import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';

/// Fable L 2026-12-23, two live payment faults in the ride's method
/// (ride_payment_method.dart), red on the real code first.
void main() {
  group('L-METHOD-CARD-EMPTY-ID', () {
    test('a cash ride + news "card" without an id: never "card:" with no '
        'id', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card'});
      expect(method.value, isNot('card:'));
      expect(method.value, 'cash', reason: 'no card to book with is known');
      expect(method.rebookBrand(null), 'cash');
    });

    test('the same from a whole projection (a read of the ride)', () {
      final method = RidePaymentMethod(label: 'Cash');
      expect(
        method.observeProjection({
          'projection': {'paymentMethod': 'card', 'paymentMethodId': ''},
        }),
        isFalse,
      );
      expect(method.value, 'cash');
    });

    test('a card with its id is still taken', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'});
      expect(method.value, 'card:pm_1');
    });
  });
}
