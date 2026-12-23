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

  group('L-METHOD-NEWS-CASH', () {
    for (final (label, id) in const [
      ('Visa', 'card:pm_visa'),
      ('Apple Pay', 'apple'),
      ('Google Pay', 'google_pay'),
    ]) {
      test('a $label ride + news "cash" (no version): stays $id, never '
          'Pay in the car again', () {
        final method = RidePaymentMethod(label: label, id: id);
        method.observeLive({'paymentMethod': 'cash'});
        expect(method.value, id);
        expect(method.paidInCar, isFalse);
      });
    }

    test('a cash ride still takes the news "card" with its id', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'});
      expect(method.value, 'card:pm_1');
    });

    test('a card ride still takes another card or Apple Pay', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
      method.observeLive({'paymentMethod': 'apple_pay'});
      expect(method.value, 'apple');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_2'});
      expect(method.value, 'card:pm_2');
    });
  });
}
