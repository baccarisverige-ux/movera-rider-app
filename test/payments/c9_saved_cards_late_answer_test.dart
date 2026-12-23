import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';

/// C9 privacy, second part (session A 22:27): the app's saved cards are
/// one list for the whole app run. A cards answer still on its way when
/// rider 1 signs out (clearLocal) must not put rider 1's cards back for
/// the next rider; nor may a failed removal of rider 1 bring them back.
void main() {
  const riderOneCard = SavedCard(
    id: 'pm_rider1',
    brand: 'visa',
    last4: '4242',
    expMonth: 12,
    expYear: 2099,
    holder: 'Rider One',
  );
  const riderTwoCard = SavedCard(
    id: 'pm_rider2',
    brand: 'mastercard',
    last4: '5555',
    expMonth: 12,
    expYear: 2099,
    holder: 'Rider Two',
  );

  test('a cards answer that lands after the sign-out is dropped', () async {
    final store = _HeldStore();
    final cards = SavedCardsController(store: store);
    final riderOne = cards.load();
    cards.clearLocal(); // rider 1 signs out
    store.answer(0, const [riderOneCard]);
    await riderOne;
    expect(cards.list(), isEmpty);
    expect(cards.isLoaded, isFalse, reason: 'nothing read for the next one');
  });

  test('rider 1\'s old answer does not replace rider 2\'s newer one', () async {
    final store = _HeldStore();
    final cards = SavedCardsController(store: store);
    final riderOne = cards.load();
    cards.clearLocal();
    final riderTwo = cards.load(); // rider 2 signs in
    store.answer(1, const [riderTwoCard]);
    await riderTwo;
    store.answer(0, const [riderOneCard]);
    await riderOne;
    expect(cards.list().map((c) => c.id), ['pm_rider2']);
  });

  test('two readers at once, no sign-out: each gets the cards (L)', () async {
    final store = _HeldStore();
    final cards = SavedCardsController(store: store);
    final first = cards.load(); // e.g. the ride's default pay
    final second = cards.load(); // e.g. the ride's payment list
    store.answer(0, const [riderOneCard]);
    await first;
    expect(cards.list().map((c) => c.id), ['pm_rider1']);
    expect(cards.isLoaded, isTrue);
    store.answer(1, const [riderOneCard]);
    await second;
    expect(cards.list().map((c) => c.id), ['pm_rider1']);
    expect(cards.isLoaded, isTrue);
  });

  test('a failed removal after the sign-out does not bring the cards '
      'back', () async {
    final store = _HeldStore(failWrite: true);
    final cards = SavedCardsController(store: store);
    final loading = cards.load();
    store.answer(0, const [riderOneCard]);
    await loading;
    final removing = cards.remove('pm_rider1');
    cards.clearLocal(); // rider 1 signs out while the removal is sent
    store.failWriteNow();
    await expectLater(removing, throwsA(isA<StateError>()));
    expect(cards.list(), isEmpty);
  });
}

/// A store whose reads and writes answer only when the test says so.
class _HeldStore implements SavedCardsStore {
  _HeldStore({this.failWrite = false});

  final bool failWrite;
  final _reads = <Completer<List<SavedCard>>>[];
  final _write = Completer<void>();

  void answer(int read, List<SavedCard> cards) => _reads[read].complete(cards);

  void failWriteNow() => _write.completeError(StateError('write failed'));

  @override
  Future<List<SavedCard>> read() {
    final read = Completer<List<SavedCard>>();
    _reads.add(read);
    return read.future;
  }

  @override
  Future<void> write(List<SavedCard> cards) =>
      failWrite ? _write.future : Future.value();
}
