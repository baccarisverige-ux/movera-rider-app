import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';

/// A payment method this app cannot name to the server, or one a ride booked
/// for later does not offer. The booking stops; it is never sent as another
/// method.
class UnknownPaymentMethodException implements Exception {
  const UnknownPaymentMethodException(this.brand);

  final String? brand;

  @override
  String toString() => 'UnknownPaymentMethodException';
}

/// The contract `PaymentMethod` of an app payment brand (`cash`, `apple`,
/// `google_pay`, `card:<id>`, an app method). The wallet is not a method of
/// its own: it pays first and the rest is paid in the car (v0.18.10).
String contractPaymentMethodOf(String? brand) {
  final known = switch (brand) {
    null => null,
    'cash' || 'wallet' => 'cash',
    'cards' || 'card' => 'card',
    final b when b.startsWith('card:') => b.length > 5 ? 'card' : null,
    final b => walletWireOf(b) ?? (isAppMethod(b) ? b : null),
  };
  return known ?? (throw UnknownPaymentMethodException(brand));
}

/// [contractPaymentMethodOf] for a price question: null (the field is left
/// out) when no known method is chosen, where a booking refuses.
String? quotePaymentMethodOf(String? brand) {
  try {
    return contractPaymentMethodOf(brand);
  } on UnknownPaymentMethodException {
    return null;
  }
}

/// The payment fields of `POST /trips`, the same for a ride now and a ride
/// booked for later: the method, the saved card or the wallet sheet's
/// payment method, the wallet agreement and the hold the rider saw.
///
/// - [cardCheck]: the bank-checked PaymentIntent of a repeat (402).
/// - [methodId]: the pm_ of the Apple Pay / Google Pay sheet.
Map<String, dynamic> tripPaymentFields({
  required String? brand,
  String? cardCheck,
  String? methodId,
  int? walletAgreement,
  Money? cardHoldShown,
}) {
  final method = contractPaymentMethodOf(brand);
  final b = brand!;
  final id = switch (method) {
    'cash' => null,
    'card' => b.startsWith('card:') ? cardCheck ?? b.substring(5) : null,
    // Apple Pay / Google Pay; Klarna, Revolut Pay and Link carry none.
    _ => walletWireOf(b) != null ? cardCheck ?? methodId : null,
  };
  return {
    'paymentMethod': method,
    'paymentMethodId': ?id,
    // D-4b: Apple Pay / Google Pay carry the rider's agreement.
    if (walletAgreement != null && walletWireOf(b) != null)
      'walletAgreement': {'version': walletAgreement, 'accepted': true},
    // Fable research M1 (contract.json#cardPayments.holdShown): the hold the
    // rider saw above Confirm; a higher real hold is 409 card_hold_changed
    // (nothing booked, nothing held). Card only.
    if (cardHoldShown != null && CardHold.paysByCard(b))
      'cardHoldShown': cardHoldShown.toJson(),
  };
}
