import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// v0.18.10 `finish.paymentMethods.booking` and v0.18.227 step A
/// BUSINESS-ALL-METHODS: which POST /trips refusals send the rider back to
/// the payment choice with the payment-method-refused box.
abstract final class PaymentRefusal {
  /// An older server (before v0.18.227) refuses a Business ride paid in the
  /// car or from the wallet with this reason; v0.18.227 never sends it.
  static const businessCardOnly = 'business_profile_card_only';

  /// L-PAY-REFUSAL-WORDS: the chosen card is no longer saved on the account
  /// (removed on another phone, for example).
  static const cardRemoved = 'card_not_found';

  /// The reason opens the payment-method-refused box and the payment choice.
  static bool opensPaymentChoice(String reason) =>
      reason.startsWith('payment_method_') ||
      reason == businessCardOnly ||
      reason == cardRemoved;

  /// After the box, Pay in car is chosen for the rider, except when Pay in car
  /// is what an older server refused for Business (choosing it again would
  /// only be refused again), and after a removed card: then the rider picks.
  static bool choosesPayInCar(String reason) =>
      reason != businessCardOnly && reason != cardRemoved;

  /// L-PAY-REFUSAL-WORDS: after a removed card the saved cards are read
  /// again, so the choice no longer lists it.
  static bool readsCardsAgain(String reason) => reason == cardRemoved;

  /// The box's words (`texts[reason]`). "Coming soon" names Pay in car only
  /// where the zone offers it ([payInCarOffered]).
  static String text(
    AppLocalizations l10n,
    String reason, {
    required bool payInCarOffered,
  }) => switch (reason) {
    'payment_method_off' => l10n.paymentMethodOff,
    'payment_method_coming_soon' =>
      payInCarOffered
          ? l10n.paymentMethodComingSoon
          : l10n.paymentMethodComingSoonOther,
    cardRemoved => l10n.paymentCardRemoved,
    // The contract's own words (appPaymentMethods / cardPayments.errorTexts).
    'payment_method_not_for_business' => l10n.paymentNotForBusiness,
    'payment_method_required' => l10n.paymentMethodRequiredFirst,
    _ => l10n.paymentMethodNotAvailable,
  };
}
