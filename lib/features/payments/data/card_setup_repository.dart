import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// The answer of `POST /rider/cards/setup-intent` the Add card page needs
/// (`contract.json#cardPayments.savedCards`): the SetupIntent's secret for
/// Stripe, the publishable key of the server's Stripe mode and the consent
/// text the server stores with the card. Never logged.
class CardSetup {
  const CardSetup({
    required this.setupIntentId,
    required this.clientSecret,
    this.publishableKey,
    this.consentText,
  });

  final String setupIntentId;
  final String clientSecret;
  final String? publishableKey;
  final String? consentText;

  @override
  String toString() => 'CardSetup($setupIntentId)';
}

/// Payment screens D-3 (Add card v2): starts a card check and saves the
/// card Stripe confirmed. The card number never reaches this class: only
/// the `pm_…` id Stripe answers.
abstract interface class CardSetupRepository {
  /// `POST /rider/cards/setup-intent`.
  Future<CardSetup> start();

  /// `POST /rider/cards { paymentMethodId, consent: true, setupIntentId }` →
  /// the saved card. [setupIntentId] names the setup whose consent text the
  /// rider read, so the server stores exactly that text.
  Future<SavedCard> save(String paymentMethodId, {String? setupIntentId});
}

class ApiCardSetupRepository implements CardSetupRepository {
  ApiCardSetupRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;

  static const setupPath = '/api/v1/rider/cards/setup-intent';
  static const cardsPath = '/api/v1/rider/cards';

  @override
  Future<CardSetup> start() async {
    final json = await _api.post(setupPath);
    final id = json['setupIntentId'];
    final secret = json['clientSecret'];
    if (id is! String || secret is! String || secret.isEmpty) {
      throw const FormatException('setup_intent_answer');
    }
    final key = json['publishableKey'];
    final consent = json['consentText'];
    return CardSetup(
      setupIntentId: id,
      clientSecret: secret,
      publishableKey: key is String && key.isNotEmpty ? key : null,
      consentText: consent is String && consent.trim().isNotEmpty
          ? consent
          : null,
    );
  }

  @override
  Future<SavedCard> save(
    String paymentMethodId, {
    String? setupIntentId,
  }) async {
    final json = await _api.post(
      cardsPath,
      // The pm_ id only in the body (Fable D-3). Sent again by Try again:
      // the server's save of one card is idempotent (upsert on the id).
      body: {
        'paymentMethodId': paymentMethodId,
        'consent': true,
        if (setupIntentId?.isNotEmpty ?? false) 'setupIntentId': setupIntentId,
      },
    );
    final id = json['paymentMethodId'];
    final brand = json['brand'];
    final last4 = json['last4'];
    final month = json['expMonth'];
    final year = json['expYear'];
    if (id is! String || brand is! String || last4 is! String) {
      throw const FormatException('saved_card_answer');
    }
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
