import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';

/// Payment screens D-1 / D-2: a method's offer in the rider's zone from its
/// loaded config, by the Payments tab's rule (walletMethodState): not in the
/// zone's methods = off; in them, `paymentOptions` decides (available /
/// coming soon / not listed = off), and an older server without
/// `paymentOptions` = available. [config] null (not readable) = unknown.
MethodOffer methodOfferIn(RiderAppConfig? config, String method) {
  if (config == null) return MethodOffer.unknown;
  if (!config.paymentMethods.contains(method)) return MethodOffer.off;
  final options = config.paymentOptions;
  if (options == null) return MethodOffer.available;
  return switch (options[method]) {
    'available' => MethodOffer.available,
    'coming_soon' => MethodOffer.comingSoon,
    _ => MethodOffer.off,
  };
}

/// What the Payment screens LIST before (or without) the zone's config:
/// Rule D, a live build lists Pay in car only; the demo every zone method.
MethodOffer unservedListingOffer(String method) =>
    UnservedPaymentMethods.current.contains(method)
    ? MethodOffer.available
    : MethodOffer.off;

/// Decision 122 (rows L-RENEWAL-NOTE-NO-CASH-ZONE, L-LIVE-CARD-RENEWAL-NOTE):
/// does the zone offer pay in the car? true = available, false = known
/// not to (off or coming soon), null = not known (no config).
bool? payInCarOfferedIn(RiderAppConfig? config) =>
    switch (methodOfferIn(config, 'cash')) {
      MethodOffer.available => true,
      MethodOffer.unknown => null,
      _ => false,
    };
