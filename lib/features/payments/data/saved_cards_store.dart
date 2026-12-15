import 'dart:convert';

import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// Where the saved cards live. Only the reference data in [SavedCard] is
/// written; never a full card number or security code.
abstract class SavedCardsStore {
  Future<List<SavedCard>> read();
  Future<void> write(List<SavedCard> cards);
}

class PrefsSavedCardsStore implements SavedCardsStore {
  const PrefsSavedCardsStore();

  static const key = 'movera_saved_cards';

  @override
  Future<List<SavedCard>> read() async {
    final prefs = await PreferencesStore.load();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded.map(SavedCard.fromJson).whereType<SavedCard>().toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> write(List<SavedCard> cards) async {
    final prefs = await PreferencesStore.load();
    if (cards.isEmpty) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(
      key,
      jsonEncode(cards.map((c) => c.toJson()).toList()),
    );
  }
}

/// Fable plan step 16 (owner order): the demo (and dev / test builds) show
/// one fixed fake saved card, [SavedCard.demo]; there is no in-app card form
/// to add another. Removing it hides it until the next read; nothing is
/// stored.
class DemoSavedCardsStore implements SavedCardsStore {
  const DemoSavedCardsStore();

  @override
  Future<List<SavedCard>> read() async => const [SavedCard.demo];

  @override
  Future<void> write(List<SavedCard> cards) async {}
}

class MemorySavedCardsStore implements SavedCardsStore {
  MemorySavedCardsStore([List<SavedCard>? cards]) : cards = [...?cards];

  List<SavedCard> cards;

  @override
  Future<List<SavedCard>> read() async => List.unmodifiable(cards);

  @override
  Future<void> write(List<SavedCard> cards) async {
    this.cards = [...cards];
  }
}

/// Saved cards in a build where they are switched off (release until card
/// entry runs through the payment provider's hosted fields and the server
/// returns tokenised methods, ARCH-7 / C-10): none, and nothing is saved.
class DisabledSavedCardsStore implements SavedCardsStore, FeatureOffRepository {
  const DisabledSavedCardsStore();

  @override
  Future<List<SavedCard>> read() async => const [];

  @override
  Future<void> write(List<SavedCard> cards) =>
      Future.error(UnsupportedError('Saved cards are not available.'));
}
