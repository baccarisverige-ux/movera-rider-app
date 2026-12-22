import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/search_payment_name.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _visa = SavedCard(
  id: 'pm_1',
  brand: 'visa',
  last4: '1234',
  expMonth: 12,
  expYear: 2034,
  holder: '',
);

class _FailingStore implements SavedCardsStore {
  @override
  Future<List<SavedCard>> read() async => throw StateError('offline');
  @override
  Future<void> write(List<SavedCard> cards) async {}
}

/// Plan job 2 (B11): the method's name on the search screen and on the
/// switch-category confirm sheet.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => L10n.use('en'));

  SearchPaymentName nameOf(RidePaymentMethod method, {SavedCardsStore? store}) {
    final cards = SavedCardsController(
      store: store ?? MemorySavedCardsStore(const [_visa]),
    );
    final name = SearchPaymentName(method, cards: () => cards);
    addTearDown(name.dispose);
    return name;
  }

  test('follows the server: cash, card, Apple Pay, and tells it', () async {
    final method = RidePaymentMethod(label: 'Cash', id: 'cash');
    final name = nameOf(method);
    var told = 0;
    name.addListener(() => told++);
    expect(name.name, isNull);
    expect(name.line(L10n.current, '3,00 kr'), 'Pay in the car · 3,00 kr');
    method.observeProjection({
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_1',
    });
    // Until the cards are read: never "Pay in the car".
    expect(name.name, 'Card');
    await pumpEventQueue();
    expect(name.name, 'Visa •••• 1234');
    expect(name.line(L10n.current, '3,00 kr'), 'Visa •••• 1234 · 3,00 kr');
    expect(told, 2);
    method.observeProjection({'paymentMethod': 'apple_pay'});
    expect(name.line(L10n.current, '3,00 kr'), 'Apple Pay · 3,00 kr');
  });

  test('an unknown card, or cards that cannot be read: "Card"', () async {
    for (final store in [MemorySavedCardsStore(const []), _FailingStore()]) {
      final name = nameOf(
        RidePaymentMethod(label: 'card:pm_x', id: 'card:pm_x'),
        store: store,
      );
      await pumpEventQueue();
      expect(name.name, 'Card');
      L10n.use('sv');
      expect(name.line(L10n.current, '3,00 kr'), 'Kort · 3,00 kr');
      L10n.use('en');
    }
  });

  test('after dispose a late card answer does nothing', () async {
    final cards = SavedCardsController(
      store: MemorySavedCardsStore(const [_visa]),
    );
    SearchPaymentName(
      RidePaymentMethod(label: 'Card', id: 'card:pm_1'),
      cards: () => cards,
    ).dispose();
    await pumpEventQueue();
  });

  for (final (lang, withEta, noEta) in [
    ('en', 'Pickup in about 4 min · Apple Pay', 'Pay in the car'),
    ('sv', 'Upphämtning om ca 4 min · Apple Pay', 'Betala i bilen'),
    ('fr', 'Prise en charge dans env. 4 min · Apple Pay', 'Payer à bord'),
  ]) {
    testWidgets('$lang: the category switch sheet names the method', (
      tester,
    ) async {
      L10n.use(lang);
      Future<void> show({int? eta, String? payment}) => tester.pumpWidget(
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
                'currentFare': {'amountMinor': 25900, 'currency': 'SEK'},
                'fare': {'amountMinor': 33900, 'currency': 'SEK'},
                'difference': {'amountMinor': 8000, 'currency': 'SEK'},
                'etaMinutes': ?eta,
                'expiresAt': DateTime.now()
                    .add(const Duration(minutes: 2))
                    .toUtc()
                    .toIso8601String(),
              })!,
              fromName: 'Movera',
              toName: 'Priority',
              currentFare: const Money(25900, 'SEK'),
              paymentName: payment,
            ),
          ),
        ),
      );
      await show(eta: 4, payment: 'Apple Pay');
      expect(find.text(withEta), findsOneWidget);
      await show(payment: 'Apple Pay');
      expect(find.text('Apple Pay'), findsOneWidget);
      await show();
      expect(find.text(noEta), findsOneWidget);
    });
  }
}
