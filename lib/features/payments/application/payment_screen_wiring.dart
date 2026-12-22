import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_screen_memory.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/data/api_saved_cards_store.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/vouchers/application/voucher_wiring.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';

/// Payment screens D-2: the one balance getter of the Payment screens. Today
/// the wallet's own value (owed money as a negative amount); at the rebase
/// on P3's wallet model this is the one line that reads `loadShown()`.
Money shownBalanceOf({
  required double balance,
  required String currency,
  Money? owed,
}) {
  if (owed != null && owed.amountMinor > 0) {
    return Money(-owed.amountMinor, owed.currency);
  }
  return Money.fromLegacyMajor(balance, currency);
}

/// Plan job 6: the zone to send with a saved default. Only the zone of a
/// document the server sent for that very zone; null for the stand-in list
/// (a zone the server does not know, or no answer): none is sent then, and
/// the server checks its default zone, as before.
String? servedZoneIdOf(RiderAppConfig? config) {
  return config == null ? null : AppScope.instance.servedZoneOf(config);
}

/// The app's [PaymentScreenController]: the rider's zone config decides the
/// methods, the shared Personal / Business choice, the per-profile default.
/// [rideZoneId]: the trip zone a [ride]'s methods come from.
PaymentScreenController appPaymentScreenController({
  required Future<Money?> Function() shownBalance,
  FeatureFlags flags = FeatureFlags.current,
  RideMethods Function()? ride,
  Future<bool> Function()? vouchersAvailable,
  String? Function()? rideZoneId,
  PaymentScreenMemory? memory,
}) {
  final scope = AppScope.instance;
  String? listZoneId;
  return PaymentScreenController(
    defaults: scope.profilePaymentDefaults,
    cards: scope.savedCards,
    // Listing: the zone's config; not readable → what Rule D lists.
    offer: (method) async {
      try {
        final zone = await currentRiderZone();
        final config = await scope.riderConfig.forZone(zone.id);
        listZoneId = servedZoneIdOf(config);
        return methodOfferIn(config, method);
      } catch (_) {
        listZoneId = null;
        return unservedListingOffer(method);
      }
    },
    // The ride sheet lists the ride's own methods only.
    initialMethods: ride == null ? UnservedPaymentMethods.current : null,
    ride: ride,
    listZoneId: ride == null ? () => listZoneId : rideZoneId,
    cardAddable: ride == null ? appCardAddable : null,
    // D-V: W&P reads the rider's zone; the ride sheet passes its trip zone's.
    vouchersAvailable:
        vouchersAvailable ?? (ride == null ? appVouchersEnabled : null),
    shownBalance: shownBalance,
    loadBusiness: RideProfileChoice.load,
    saveBusiness: RideProfileChoice.save,
    businessAllowed: flags.businessProfile,
    memory: memory,
  );
}

PaymentScreenMemory? _appMemory;

/// Job C9: the app's memory of the Payments tab, forgotten with the
/// rider's saved cards (the sign-out wipe, also on another rider's
/// sign-in).
PaymentScreenMemory appPaymentScreenMemory() =>
    _appMemory ??= PaymentScreenMemory.forCards(AppScope.instance.savedCards);

/// The ride's payment choice, read-only (Fable D-2 fault 2): the sheet
/// opened from Choose a ride lists exactly what the ride can select.
RideMethods rideMethodsOf(
  RideSelectionController ride, {
  bool? cardsOnServer,
}) => RideMethods(
  selectable: [for (final p in ride.payments()) p.brand],
  comingSoon: [for (final p in ride.comingSoonPayments()) p.brand],
  current: ride.selectedPaymentItem()?.brand,
  // D-3: a card can be added for this ride only where its trip zone takes
  // card now (the server's paymentOptions say available); never on the web
  // (no Stripe card field there).
  cardAddable:
      !kIsWeb &&
      (cardsOnServer ?? appCardsOnServer()) &&
      ride.zonePaymentMethods.contains('card') &&
      ride.paymentStatusOf('cards') == 'available' &&
      // Not where the ride could not be paid with it.
      (!ride.createsReservation || LaterRideMethods.offers('cards')),
);

/// D-3, Wallet & Payments: a card can be added in the rider's zone now (its
/// config says card available); not readable, off, coming soon or the web:
/// no "+ Add payment method".
Future<bool> appCardAddable() async {
  try {
    final zone = await currentRiderZone();
    return cardAddableIn(
      await AppScope.instance.riderConfig.forZone(zone.id),
      cardsOnServer: appCardsOnServer(),
    );
  } catch (_) {
    return false;
  }
}

/// D-3: the rule of [appCardAddable] for one zone config: card available in
/// the config, the saved cards on the server, not the web.
bool cardAddableIn(
  RiderAppConfig config, {
  required bool cardsOnServer,
  bool web = kIsWeb,
}) =>
    !web &&
    cardsOnServer &&
    methodOfferIn(config, 'card') == MethodOffer.available;

/// D-3: the saved cards come from the server (release builds). A demo or
/// test build has no server to add a card to: no "+ Add payment method".
bool appCardsOnServer() =>
    AppScope.instance.savedCardsStore is ApiSavedCardsStore;

/// The Receipts controller (D-5) the Payment screens mount, loading.
BusinessReceiptEmailController appReceiptsController() =>
    BusinessReceiptEmailController(
      ApiBusinessReceiptEmailRepository(AppScope.instance.api),
    )..load();

/// D-3 (Fable FIX 3): after the Add flow added or removed a card, the ride
/// keeps its method by brand ([before]). The ride's choice is an index into
/// its list, so a new or removed card shifts it. When [before] itself was
/// removed, the ride's own rule for a method that is gone: Pay in car, else
/// the first row (as its `_keepPayment`); never another card by index.
/// Public members only (ride_selection_controller.dart is not edited).
void keepRideMethod(RideSelectionController ride, String? before) {
  final list = ride.payments();
  if (before != null && list.any((item) => item.brand == before)) {
    ride.selectPaymentByBrand(before);
    return;
  }
  final cash = list.indexWhere((item) => item.brand == 'cash');
  ride.selectedPayment = cash >= 0 ? cash : 0;
}

/// Job C9: tests start each as a fresh app run (test/flutter_test_config).
@visibleForTesting
void forgetAppPaymentScreenMemory() => _appMemory?.forget();
