import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable / orchestrator order (rider #810, bug older than P3): Choose your
/// ride kept the chosen payment as a POSITION in the live list of rows. When
/// the saved cards changed while the screen was open (a card added, removed
/// or expired elsewhere through the shared SavedCardsController), the same
/// position pointed at ANOTHER row: another card, or cash. The choice is now
/// kept by the row's stable id (its brand: cash, apple, wallet, card:<id>).
/// Every case below fails on 03c2b9d8.
SavedCard _card(String id, {int expYear = 2034}) => SavedCard(
  id: id,
  brand: 'visa',
  last4: id.substring(id.length - 4),
  expMonth: 12,
  expYear: expYear,
  holder: '',
);

late MemorySavedCardsStore _store;
late SavedCardsController _cards;

Future<RideSelectionController> _selection(
  List<SavedCard> cards, {
  DefaultPaymentStore? paymentStore,
}) async {
  _store = MemorySavedCardsStore(cards);
  _cards = SavedCardsController(store: _store);
  await _cards.load();
  final s = RideSelectionController(
    currency: 'SEK',
    savedCards: _cards,
    paymentStore: paymentStore,
  );
  addTearDown(s.dispose);
  return s;
}

/// The cards change elsewhere (another screen, through the shared controller).
Future<void> _cardsBecome(List<SavedCard> cards) async {
  _store.cards = [...cards];
  await _cards.load();
}

void _choose(RideSelectionController s, String brand) {
  final i = s.payments().indexWhere((item) => item.brand == brand);
  expect(i, isNot(-1), reason: '$brand offered');
  s.selectPayment(i);
}

String? _chosen(RideSelectionController s) => s.selectedPaymentItem()?.brand;

final _a = _card('pm_aaaa1111');
final _b = _card('pm_bbbb2222');
final _c = _card('pm_cccc3333');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('(a) cards A, B; the rider chose B; A is removed: still B', () async {
    final s = await _selection([_a, _b]);
    _choose(s, 'card:${_b.id}');
    await _cardsBecome([_b]);
    expect(_chosen(s), 'card:${_b.id}');
  });

  test('(b) chose A; a new card is added before it: still A', () async {
    final s = await _selection([_a, _b]);
    _choose(s, 'card:${_a.id}');
    await _cardsBecome([_c, _a, _b]);
    expect(_chosen(s), 'card:${_a.id}');
  });

  test(
    '(c) chose cash / Apple Pay; a card is added or removed: still cash / Apple Pay',
    () async {
      final s = await _selection([_a, _b]);
      _choose(s, 'cash');
      await _cardsBecome([_a, _b, _c]);
      expect(_chosen(s), 'cash');
      await _cardsBecome([_b]);
      expect(_chosen(s), 'cash');
      // Apple Pay sits above the cards, so it never moved; kept by id all the same.
      _choose(s, 'apple');
      await _cardsBecome([_c, _a, _b]);
      expect(_chosen(s), 'apple');
    },
  );

  test(
    '(d) chose B; B itself is removed: the default (cash); the saved default is not overwritten',
    () async {
      final memory = MemoryDefaultPaymentStore();
      final s = await _selection([_a, _b, _c], paymentStore: memory);
      _choose(s, 'card:${_b.id}');
      expect(memory.value, 'card:${_b.id}');
      await _cardsBecome([_a, _c]);
      expect(_chosen(s), 'cash');
      expect(
        memory.value,
        'card:${_b.id}',
        reason: 'only a pick by the rider saves the default',
      );
    },
  );

  test(
    '(e) chose B; B expires (no longer usable): the default, as (d)',
    () async {
      final s = await _selection([_a, _b, _c]);
      _choose(s, 'card:${_b.id}');
      await _cardsBecome([_a, _card(_b.id, expYear: 2020), _c]);
      expect(_chosen(s), 'cash');
    },
  );

  test(
    '(f) after (a) the booking reads card B: the value Book now sends as paymentMethodId',
    () async {
      final s = await _selection([_a, _b]);
      _choose(s, 'card:${_b.id}');
      await _cardsBecome([_b]);
      // select_ride_book_now.dart: paymentItem = selectedPaymentItem(); paymentMethodId: payment.brand.
      final item = s.selectedPaymentItem()!;
      expect(item.brand, 'card:${_b.id}');
      expect(s.savedCardFor(item.brand)?.id, _b.id);
    },
  );

  test('(g) quoteCardDebtFor follows the same resolved choice', () async {
    final s = await _selection([_a, _b]);
    s.adoptQuote(
      'economy',
      ApiQuoteRepository.contractQuoteOf({
        'quoteId': 'qte_g',
        'categoryId': 'economy',
        'total': {'amountMinor': 12900, 'currency': 'SEK'},
        'fareLines': [
          {
            'code': 'base',
            'amount': {'amountMinor': 12900, 'currency': 'SEK'},
          },
        ],
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
        'cardDebt': {'amountMinor': 18000, 'currency': 'SEK'},
      })!,
    );
    _choose(s, 'cash');
    expect(s.quoteCardDebtFor('economy'), isNull);
    await _cardsBecome([_a, _b, _c]);
    expect(
      s.quoteCardDebtFor('economy'),
      isNull,
      reason: 'still cash: pay in car takes no card debt',
    );
    _choose(s, 'card:${_b.id}');
    await _cardsBecome([_b, _c]);
    expect(s.quoteCardDebtFor('economy'), const Money(18000, 'SEK'));
  });
}
