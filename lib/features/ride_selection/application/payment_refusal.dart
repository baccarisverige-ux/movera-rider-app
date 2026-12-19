/// v0.18.10 `finish.paymentMethods.booking` and v0.18.227 step A
/// BUSINESS-ALL-METHODS: which POST /trips refusals send the rider back to
/// the payment choice with the payment-method-refused box.
abstract final class PaymentRefusal {
  /// An older server (before v0.18.227) refuses a Business ride paid in the
  /// car or from the wallet with this reason; v0.18.227 never sends it.
  static const businessCardOnly = 'business_profile_card_only';

  /// The reason opens the payment-method-refused box and the payment choice.
  static bool opensPaymentChoice(String reason) =>
      reason.startsWith('payment_method_') || reason == businessCardOnly;

  /// After the box, Pay in car is chosen for the rider, except when Pay in car
  /// is what an older server refused for Business (choosing it again would
  /// only be refused again): then the rider picks.
  static bool choosesPayInCar(String reason) => reason != businessCardOnly;
}
