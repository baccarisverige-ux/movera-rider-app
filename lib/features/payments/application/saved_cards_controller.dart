import 'package:flutter/foundation.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

export 'package:movera_rider/features/payments/domain/saved_card.dart';

/// The rider's saved cards. The list is cached so [list] is synchronous
/// for ride selection; call [load] once.
///
/// Fable plan step 16 (owner order): the app has no card form of its own
/// and no method that takes a card number; a card is added only through
/// Stripe's own sheet. The demo lists one fixed fake card
/// ([DemoSavedCardsStore]).
class SavedCardsController extends ChangeNotifier {
  SavedCardsController({SavedCardsStore? store})
    : _store = store ?? const PrefsSavedCardsStore();

  final SavedCardsStore _store;
  List<SavedCard> _cards = const [];
  bool _loaded = false;

  /// Privacy (session A 22:27; L 22:54): raised ONLY by [clearLocal] (a
  /// sign-out, another rider's sign-in). A read notes it when it begins
  /// and drops its answer only when a clearing came between, so a read
  /// still on its way at a sign-out never puts its cards back, while two
  /// reads of the same rider at once both keep theirs.
  int _signIn = 0;

  bool get isLoaded => _loaded;

  Future<void> load() async {
    final signIn = _signIn;
    final cards = await _store.read();
    if (signIn != _signIn) return;
    _cards = cards;
    _loaded = true;
    notifyListeners();
  }

  /// Forgets the signed-out rider's cards in memory.
  void clearLocal() {
    _signIn++;
    _cards = const [];
    _loaded = false;
    notifyListeners();
  }

  List<SavedCard> list() => List.unmodifiable(_cards);

  bool get hasCards => _cards.isNotEmpty;

  /// rider-u131: the cards a ride can still be paid with. A card saved in
  /// August that expires in September stayed bookable (and the default) in
  /// October.
  List<SavedCard> usable({DateTime? now}) => List.unmodifiable(
    _cards.where(
      (card) => SavedCard.expiryInFuture(card.expMonth, card.expYear, now: now),
    ),
  );

  SavedCard? byId(String id) {
    for (final card in _cards) {
      if (card.id == id) return card;
    }
    return null;
  }

  /// The card behind a `card:<id>` payment brand, or null.
  SavedCard? byMethodBrand(String brand) {
    if (!brand.startsWith('card:')) return null;
    return byId(brand.substring('card:'.length));
  }

  static String displayName(SavedCard card) => card.displayName;
  static String expiryLabel(SavedCard card) => card.expiryLabel;

  Future<void> remove(String id) async {
    if (!_loaded) await load();
    final next = _cards.where((c) => c.id != id).toList();
    if (next.length == _cards.length) return;
    final before = _cards;
    final signIn = _signIn;
    _cards = next;
    try {
      await _store.write(_cards);
    } catch (_) {
      // Payment screens D-1 (Fable): a failed removal keeps the card shown,
      // unless the rider signed out meanwhile (C9 privacy).
      if (signIn == _signIn) {
        _cards = before;
        notifyListeners();
      }
      rethrow;
    }
    notifyListeners();
  }
}
