import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// A removal this store will not send: no successful read yet, the last read
/// failed, or the write would drop more than one card. Nothing is deleted;
/// the app says "could not remove, try again".
class SavedCardsWriteRefused implements Exception {
  const SavedCardsWriteRefused(this.why);

  final String why;

  @override
  String toString() => 'SavedCardsWriteRefused($why)';
}

/// Payment screens D-1 (P2b foundations): the rider's saved cards from the
/// server (`GET /rider/cards`, `DELETE /rider/cards/{paymentMethodId}`,
/// `contract.json#cardPayments`), behind the existing [SavedCardsStore].
/// Only while the zone offers card ([cardOffered]); card off: no rows and
/// no call. A server that cannot be reached: no rows and no error, so Pay in
/// car stays selectable. Adding a card comes in step D-3 (Stripe's own
/// fields); [write] only removes.
///
/// Fable D-1 fix 1: a delete can never widen. [write] deletes only a card
/// that was in the list of the most recent SUCCESSFUL read and is missing
/// from the list written; at most one per call; it refuses everything
/// ([SavedCardsWriteRefused]) while no read has succeeded or the last one
/// failed. The known list is updated after each successful DELETE.
class ApiSavedCardsStore implements SavedCardsStore, ServerBackedRepository {
  ApiSavedCardsStore({
    required ApiClient api,
    required Future<bool> Function() cardOffered,
  }) : _api = api,
       _cardOffered = cardOffered;

  final ApiClient _api;
  final Future<bool> Function() _cardOffered;

  /// The cards of the most recent successful read; null while the last read
  /// failed or none has succeeded.
  List<SavedCard>? _known;

  static const path = '/api/v1/rider/cards';

  /// The most recent read succeeded (an empty list then really means "no
  /// cards"); false after a failed read or before any read. The per-profile
  /// default never treats an unread list as "card removed".
  bool get lastReadOk => _known != null;

  @override
  Future<List<SavedCard>> read() async {
    try {
      if (!await _cardOffered()) {
        _known = const [];
        return const [];
      }
      final json = await _api.get(path);
      final raw = json['cards'];
      final cards = <SavedCard>[
        if (raw is List)
          for (final item in raw)
            if (_card(item) case final SavedCard card) card,
      ];
      return _known = List.unmodifiable(cards);
    } catch (error) {
      _known = null;
      AppLog.warning(
        'payments.saved_cards_read_failed',
        extra: {'error': '$error'},
      );
      return const [];
    }
  }

  @override
  Future<void> write(List<SavedCard> cards) async {
    final known = _known;
    final keep = {for (final c in cards) c.id};
    final knownIds = {for (final c in known ?? const <SavedCard>[]) c.id};
    // A card not read from the server is an add: never here (D-3).
    if (keep.any((id) => !knownIds.contains(id))) {
      throw UnsupportedError('A card is added through the card sheet (D-3).');
    }
    if (known == null) {
      throw const SavedCardsWriteRefused('no_successful_read');
    }
    final dropped = [
      for (final c in known)
        if (!keep.contains(c.id)) c,
    ];
    if (dropped.length > 1) {
      throw const SavedCardsWriteRefused('more_than_one_card');
    }
    for (final card in dropped) {
      await _api.delete('$path/${Uri.encodeComponent(card.id)}');
      _known = List.unmodifiable([
        for (final c in _known ?? known)
          if (c.id != card.id) c,
      ]);
    }
  }

  /// One card of the answer; a card without month / year is kept with no
  /// known expiry (12 / 2099, as the server's own view), never dropped.
  static SavedCard? _card(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['paymentMethodId'];
    final brand = raw['brand'];
    final last4 = raw['last4'];
    final month = raw['expMonth'];
    final year = raw['expYear'];
    if (id is! String || brand is! String || last4 is! String) return null;
    final known = month is int && year is int;
    return SavedCard(
      id: id,
      brand: brand,
      last4: last4,
      expMonth: known ? month : 12,
      expYear: known ? year : 2099,
      holder: '',
    );
  }
}
