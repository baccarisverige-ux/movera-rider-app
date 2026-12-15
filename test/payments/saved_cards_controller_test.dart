import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved cards. Fable plan step 16 (owner order): the in-app Add card form
/// and its card-number rules are gone; cards are references (brand, last
/// four, expiry, name) that a store holds, and the demo has one fixed fake
/// card.
void main() {
  final now = DateTime(2026, 10, 13);

  const visa = SavedCard(
    id: 'c1',
    brand: 'visa',
    last4: '4242',
    expMonth: 8,
    expYear: 2028,
    holder: 'Anna Berg',
  );
  const mastercard = SavedCard(
    id: 'c2',
    brand: 'mastercard',
    last4: '4444',
    expMonth: 1,
    expYear: 2030,
    holder: 'Erik',
  );

  test('expiry: usable through the last day of its month', () {
    expect(SavedCard.expiryInFuture(8, 2028, now: now), isTrue);
    expect(SavedCard.expiryInFuture(10, 2026, now: now), isTrue);
    expect(SavedCard.expiryInFuture(9, 2026, now: now), isFalse);
    expect(SavedCard.expiryInFuture(12, 2025, now: now), isFalse);
  });

  group('SavedCardsController', () {
    test('a card keeps only brand, last4, expiry and name', () async {
      final store = MemorySavedCardsStore([visa]);
      final cards = SavedCardsController(store: store);
      await cards.load();
      final card = cards.list().single;
      expect(card.displayName, 'Visa •••• 4242');
      expect(SavedCardsController.displayName(card), 'Visa •••• 4242');
      expect(card.expiryLabel, '08/28');
      expect(SavedCardsController.expiryLabel(card), '08/28');
      expect(card.methodBrand, 'card:c1');
      expect(cards.hasCards, isTrue);
      expect(cards.byMethodBrand('card:c1'), isNotNull);
      expect(cards.byMethodBrand('cash'), isNull);
      expect(card.toJson().keys.toSet(), {
        'id',
        'brand',
        'last4',
        'expMonth',
        'expYear',
        'holder',
      });
    });

    test('mastercard is named Mastercard', () {
      expect(mastercard.displayName, 'Mastercard •••• 4444');
      expect(mastercard.expiryLabel, '01/30');
    });

    test('usable leaves out a card that has since expired', () async {
      final cards = SavedCardsController(
        store: MemorySavedCardsStore([
          visa,
          const SavedCard(
            id: 'old',
            brand: 'visa',
            last4: '1111',
            expMonth: 9,
            expYear: 2026,
            holder: 'Anna',
          ),
        ]),
      );
      await cards.load();
      expect(cards.usable(now: now).map((c) => c.id), ['c1']);
    });

    test('remove drops the card and notifies', () async {
      final store = MemorySavedCardsStore([visa, mastercard]);
      final cards = SavedCardsController(store: store);
      var notified = 0;
      cards.addListener(() => notified++);
      await cards.load();
      expect(cards.list().length, 2);
      await cards.remove('c1');
      expect(cards.list().map((c) => c.id), ['c2']);
      expect(store.cards.map((c) => c.id), ['c2']);
      await cards.remove('missing');
      expect(cards.list().length, 1);
      expect(notified, greaterThanOrEqualTo(2));
    });

    test(
      'cards persist across controller instances (SharedPreferences)',
      () async {
        SharedPreferences.setMockInitialValues({});
        await const PrefsSavedCardsStore().write(const [visa]);

        final second = SavedCardsController();
        expect(second.list(), isEmpty);
        await second.load();
        expect(second.list().single.id, 'c1');
        expect(second.list().single.displayName, 'Visa •••• 4242');
        expect(second.list().single.holder, 'Anna Berg');

        await second.remove('c1');
        final third = SavedCardsController();
        await third.load();
        expect(third.list(), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(PrefsSavedCardsStore.key), isNull);
      },
    );

    test('a corrupt store reads as no cards', () async {
      SharedPreferences.setMockInitialValues({
        PrefsSavedCardsStore.key: 'not json',
      });
      final cards = SavedCardsController();
      await cards.load();
      expect(cards.list(), isEmpty);
    });

    test('the demo store: one fixed fake card, nothing stored', () async {
      final cards = SavedCardsController(store: const DemoSavedCardsStore());
      await cards.load();
      expect(cards.list(), [SavedCard.demo]);
      expect(cards.list().single.displayName, 'Visa •••• 4242');
      expect(cards.usable(now: now), [SavedCard.demo]);
      await cards.remove(SavedCard.demo.id);
      expect(cards.list(), isEmpty);
      await cards.load();
      expect(cards.list(), [SavedCard.demo]);
    });
  });
}
