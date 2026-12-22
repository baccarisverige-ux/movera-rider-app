import 'package:movera_rider/core/api/api_error.dart';

/// Payment screens D-4b (contract.json#cardPayments.walletAgreement, since
/// 0.18.226): the later-charge agreement of Apple Pay / Google Pay. [text]
/// is the server's, already in the rider's language with the wallet's name
/// filled in; the app shows it as received. [accepted]: this rider agreed
/// to this [version] of this wallet type (the server remembers it).
class WalletAgreement {
  const WalletAgreement({
    required this.version,
    required this.text,
    required this.accepted,
    this.publishableKey,
  });

  final int version;
  final String text;
  final bool accepted;

  /// v0.18.229 (walletAgreement.publishableKey, optional): the zone
  /// account's PUBLIC Stripe key, so the Apple Pay / Google Pay sheet can
  /// open before the booking exists. Null from an older server or with no
  /// key configured: the app then offers no wallet row.
  final String? publishableKey;
}

/// D-4b: the wire name of a wallet payment method (`apple_pay` /
/// `google_pay`) for an app brand, else null.
String? walletWireOf(String brand) => switch (brand) {
  'apple' || 'apple_pay' => 'apple_pay',
  'google' || 'google_pay' => 'google_pay',
  _ => null,
};

/// "Google Pay" for a ride paid with it, else "Apple Pay": the name in 402
/// `wallet_no_higher_price`, which only a wallet ride gets.
String walletNameOf(String? paidWith) =>
    (paidWith ?? '').toLowerCase().startsWith('google')
    ? 'Google Pay'
    : 'Apple Pay';

/// D-4b (contract.json#cardPayments.walletAgreement.rule): POST /trips
/// refused the agreement sent (400 wallet_agreement_required / 409
/// wallet_agreement_outdated); nothing was booked or held.
bool isWalletAgreementRefused(Object error) =>
    error is ApiError &&
    (error.detail == 'wallet_agreement_required' ||
        error.detail == 'wallet_agreement_outdated');
