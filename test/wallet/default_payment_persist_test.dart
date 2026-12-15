import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/local_payment_repository.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';

void main() {
  test('default payment method survives a new repository instance', () async {
    final memory = MemoryDefaultPaymentStore();
    final first = LocalPaymentRepository(store: memory);
    await first.setDefault('swish');

    final second = LocalPaymentRepository(store: memory);
    await second.restore();
    expect(second.defaultId, 'swish');
  });

  test('ride selection restores the saved payment brand', () async {
    // Fable plan step 16: no generic Card row without a saved card; the
    // saved brand is the demo's fixed fake card.
    final cards = SavedCardsController(store: const DemoSavedCardsStore());
    await cards.load();
    final memory = MemoryDefaultPaymentStore('card:demo-visa-4242');
    final selection = RideSelectionController(
      paymentStore: memory,
      savedCards: cards,
    );
    // Cash is the default until the saved choice is restored.
    expect(selection.payments()[selection.selectedPayment].brand, 'cash');

    await selection.restoreDefaultPayment();
    expect(
      selection.payments()[selection.selectedPayment].brand,
      'card:demo-visa-4242',
    );

    selection.selectPayment(
      selection.payments().indexWhere((item) => item.brand == 'cash'),
    );
    expect(memory.value, 'cash');
  });
}
