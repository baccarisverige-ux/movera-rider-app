import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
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

/// The app's [PaymentScreenController]: the rider's zone config decides the
/// methods, the shared Personal / Business choice, the per-profile default.
PaymentScreenController appPaymentScreenController({
  required Future<Money?> Function() shownBalance,
  FeatureFlags flags = FeatureFlags.current,
  RideMethods Function()? ride,
}) {
  final scope = AppScope.instance;
  return PaymentScreenController(
    defaults: scope.profilePaymentDefaults,
    cards: scope.savedCards,
    // Listing: the zone's config; not readable → what Rule D lists.
    offer: (method) async {
      try {
        final zone = await currentRiderZone();
        return methodOfferIn(await scope.riderConfig.forZone(zone.id), method);
      } catch (_) {
        return unservedListingOffer(method);
      }
    },
    // The ride sheet lists the ride's own methods only.
    initialMethods: ride == null ? UnservedPaymentMethods.current : null,
    ride: ride,
    shownBalance: shownBalance,
    loadBusiness: RideProfileChoice.load,
    saveBusiness: RideProfileChoice.save,
    businessAllowed: flags.businessProfile,
  );
}

/// The ride's payment choice, read-only (Fable D-2 fault 2): the sheet
/// opened from Choose a ride lists exactly what the ride can select.
RideMethods rideMethodsOf(RideSelectionController ride) => RideMethods(
  selectable: [for (final p in ride.payments()) p.brand],
  comingSoon: [for (final p in ride.comingSoonPayments()) p.brand],
  current: ride.selectedPaymentItem()?.brand,
);

/// The Receipts controller (D-5) the Payment screens mount, loading.
BusinessReceiptEmailController appReceiptsController() =>
    BusinessReceiptEmailController(
      ApiBusinessReceiptEmailRepository(AppScope.instance.api),
    )..load();
