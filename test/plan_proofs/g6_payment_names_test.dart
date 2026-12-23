import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/search_payment_name.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';

const _visa = SavedCard(
  id: 'pm_1',
  brand: 'visa',
  last4: '1234',
  expMonth: 12,
  expYear: 2034,
  holder: '',
);

/// The real store answers a failed read with an empty list
/// (api_saved_cards_store.dart): first that, then the cards.
class _EmptyThenCards implements SavedCardsStore {
  int reads = 0;
  @override
  Future<List<SavedCard>> read() async => ++reads == 1 ? const [] : [_visa];
  @override
  Future<void> write(List<SavedCard> cards) async {}
}

/// Session G, G6 (names only, no payment call).
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  // M27 (L-TEST-PAY-NAMES-LOAD): the two tests below ran on the real clock
  // with 5-10 ms tries, so on a busy machine the try came before the first
  // check ("Visa •••• 1234" where "Card" was expected). The test clock now
  // moves only when the test says so: the same checks, no race.
  test('L-SEARCH-CARD-NAME-EMPTY: a failed card read is tried again', () {
    fakeAsync((time) {
      final store = _EmptyThenCards();
      final cards = SavedCardsController(store: store);
      final name = SearchPaymentName(
        RidePaymentMethod(label: 'card:pm_1', id: 'card:pm_1'),
        cards: () => cards,
        retryDelays: const [Duration(milliseconds: 10)],
      );
      var told = 0;
      name.addListener(() => told++);
      time.flushMicrotasks();
      expect(name.name, 'Card', reason: 'the first read failed');
      expect(store.reads, 1, reason: 'no try before its time');
      time.elapse(const Duration(milliseconds: 9));
      expect(store.reads, 1, reason: 'no try before its time');
      time.elapse(const Duration(milliseconds: 21));
      expect(store.reads, 2);
      expect(name.name, 'Visa •••• 1234');
      expect(told, greaterThan(0));
      name.dispose();
    });
  });

  test('L-SEARCH-CARD-NAME-EMPTY: an unknown card stops after the tries', () {
    fakeAsync((time) {
      var reads = 0;
      final cards = SavedCardsController(store: _Counting(() => reads++));
      final name = SearchPaymentName(
        RidePaymentMethod(label: 'card:pm_x', id: 'card:pm_x'),
        cards: () => cards,
        retryDelays: const [
          Duration(milliseconds: 5),
          Duration(milliseconds: 5),
        ],
      );
      time.elapse(const Duration(milliseconds: 60));
      expect(reads, 3, reason: 'the first read and two tries, no more');
      time.elapse(const Duration(seconds: 5));
      expect(reads, 3, reason: 'no more tries later either');
      expect(name.name, 'Card');
      name.dispose();
    });
  });

  testWidgets(
    'L-CATEGORY-SHEET-OLD-METHOD: the open sheet follows the method',
    (tester) async {
      final payment = ValueNotifier<String?>('Apple Pay');
      addTearDown(payment.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpgradeConfirmSheet(
              quote: UpgradeQuote.fromJson({
                'kind': 'category',
                'tripId': 'trp_1',
                'validitySeconds': 30,
                'upgradeQuoteId': 'uq_1',
                'fromCategoryId': 'economy',
                'toCategoryId': 'priority',
                'fare': {'amountMinor': 33900, 'currency': 'SEK'},
                'difference': {'amountMinor': 8000, 'currency': 'SEK'},
                'expiresAt': DateTime.now()
                    .add(const Duration(minutes: 2))
                    .toUtc()
                    .toIso8601String(),
              })!,
              fromName: 'Movera',
              toName: 'Priority',
              currentFare: const Money(25900, 'SEK'),
              paymentName: payment.value,
              paymentNames: payment,
            ),
          ),
        ),
      );
      expect(find.text('Apple Pay'), findsOneWidget);
      // Another phone moves the ride to a card while the sheet is open.
      payment.value = 'Visa •••• 1234';
      await tester.pump();
      expect(find.text('Apple Pay'), findsNothing);
      expect(find.text('Visa •••• 1234'), findsOneWidget);
    },
  );
}

class _Counting implements SavedCardsStore {
  _Counting(this.onRead);
  final void Function() onRead;
  @override
  Future<List<SavedCard>> read() async {
    onRead();
    return const [];
  }

  @override
  Future<void> write(List<SavedCard> cards) async {}
}
