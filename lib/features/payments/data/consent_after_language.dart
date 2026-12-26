import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// The server answers a text the rider agrees to in the language it knows
/// the app to show. These two let a language report that is on its way
/// ([reported], with its own short limit) go first, then ask as always.
class CardSetupAfterLanguage implements CardSetupRepository {
  CardSetupAfterLanguage(this._inner, this._reported);

  final CardSetupRepository _inner;
  final Future<void> Function() _reported;

  @override
  Future<CardSetup> start() async {
    await _reported();
    return _inner.start();
  }

  @override
  Future<SavedCard> save(String paymentMethodId, {String? setupIntentId}) =>
      _inner.save(paymentMethodId, setupIntentId: setupIntentId);
}

class WalletAgreementAfterLanguage implements WalletAgreementRepository {
  WalletAgreementAfterLanguage(this._inner, this._reported);

  final WalletAgreementRepository _inner;
  final Future<void> Function() _reported;

  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  }) async {
    await _reported();
    return _inner.read(method: method, zoneId: zoneId);
  }
}
