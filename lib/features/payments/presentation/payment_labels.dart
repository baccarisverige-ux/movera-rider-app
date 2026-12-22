import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The name of a receipt's card method (`card | apple_pay | google_pay`).
String cardMethodLabel(String? wire) => switch (wire) {
  'apple_pay' => 'Apple Pay',
  'google_pay' => 'Google Pay',
  _ => L10n.current.payCard,
};

/// A ride payment method's name as the rider reads it. The stored name
/// ("Cash") stays the method's identity; only what is shown is translated.
String paymentNameFor(String brand, String name) => switch (brand) {
  'cash' => L10n.current.payCash,
  'cards' => L10n.current.payCard,
  'wallet' => L10n.current.moveraWallet,
  _ => name,
};

/// The line under a payment method: the built-in English lines are
/// translated, anything else (a card's expiry, a server text) is shown as is.
String paymentDetailFor(String brand, String detail) => switch (detail) {
  'Pay the driver in cash' => L10n.current.payDriverCash,
  'Pay from your balance' => L10n.current.payFromBalance,
  'Pays when the search starts' => L10n.current.paysWhenSearchStarts,
  _ => detail,
};

/// A payment method stored on a ride by its English name ("Cash", "Card",
/// "Movera Wallet") as the rider reads it; other names (Apple Pay, a card's
/// "Visa •••• 4242") are shown as they are.
///
/// rider-u231: a ride restored from the server without a label holds the
/// method id instead ('cash', 'wallet', 'cards', `card:<id>`); those read
/// as the same translated names.
String paymentLabelFor(String stored) {
  final value = stored.trim();
  if (value.startsWith('card:')) return L10n.current.payCard;
  // v0.18.229 (P2 K5a): Klarna, Revolut Pay and Link by their brand names.
  final app = appMethodName(value);
  if (app != null) return app;
  return switch (value) {
    'Cash' || 'cash' => L10n.current.payCash,
    'Card' || 'card' || 'cards' => L10n.current.payCard,
    // The server's words and the app's own brand for the same method.
    'apple' || 'apple_pay' => 'Apple Pay',
    'google' || 'google_pay' => 'Google Pay',
    'Movera Wallet' || 'wallet' => L10n.current.moveraWallet,
    _ => stored,
  };
}
