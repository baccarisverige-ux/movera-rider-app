import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// Payment screens D-1 (P2b foundations): the rider's saved cards from the
/// server (`GET /rider/cards`, `DELETE /rider/cards/{paymentMethodId}`,
/// `contract.json#cardPayments`), behind the existing [SavedCardsStore].
/// Only while the zone offers card ([cardOffered]); card off: no rows and
/// no call. A server that cannot be reached: no rows and no error, so Pay in
/// car stays selectable. Adding a card comes in step D-3 (Stripe's own
/// fields); [write] only removes.
class ApiSavedCardsStore implements SavedCardsStore, ServerBackedRepository {
  ApiSavedCardsStore({
    required ApiClient api,
    required Future<bool> Function() cardOffered,
  }) : _api = api,
       _cardOffered = cardOffered;

  final ApiClient _api;
  final Future<bool> Function() _cardOffered;
  List<SavedCard> _last = const [];

  static const path = '/api/v1/rider/cards';

  @override
  Future<List<SavedCard>> read() async {
    try {
      if (!await _cardOffered()) return _last = const [];
      final json = await _api.get(path);
      final raw = json['cards'];
      final cards = <SavedCard>[
        if (raw is List)
          for (final item in raw)
            if (_card(item) case final SavedCard card) card,
      ];
      return _last = List.unmodifiable(cards);
    } catch (error) {
      AppLog.warning(
        'payments.saved_cards_read_failed',
        extra: {'error': '$error'},
      );
      return const [];
    }
  }

  @override
  Future<void> write(List<SavedCard> cards) async {
    final keep = {for (final c in cards) c.id};
    final known = {for (final c in _last) c.id};
    if (keep.any((id) => !known.contains(id))) {
      throw UnsupportedError('A card is added through the card sheet (D-3).');
    }
    for (final card in _last) {
      if (!keep.contains(card.id)) {
        await _api.delete('$path/${Uri.encodeComponent(card.id)}');
      }
    }
    _last = List.unmodifiable(cards);
  }

  static SavedCard? _card(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['paymentMethodId'];
    final brand = raw['brand'];
    final last4 = raw['last4'];
    final month = raw['expMonth'];
    final year = raw['expYear'];
    if (id is! String ||
        brand is! String ||
        last4 is! String ||
        month is! int ||
        year is! int) {
      return null;
    }
    return SavedCard(
      id: id,
      brand: brand,
      last4: last4,
      expMonth: month,
      expYear: year,
      holder: '',
    );
  }
}
