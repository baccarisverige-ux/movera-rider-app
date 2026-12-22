import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';

// W2 switch: the app wiring of the booked-ride switch. Loaded with the
// switch only (ride_payment_switch.dart is a deferred import of the
// ride screens).

/// The app's [bookedRideMethods]: the TRIP's pickup zone config (not the
/// rider's own zone), the saved cards, the phone's wallet with that zone's
/// public key (as the booking asks it).
Future<RideMethods> appBookedRideMethods(
  String current, {
  double? pickupLat,
  double? pickupLng,
}) => startAppBookedRideMethods(pickupLat: pickupLat, pickupLng: pickupLng)(
  current,
);

/// [appBookedRideMethods] with its reads started now ([startBookedRideMethods]).
Future<RideMethods> Function(String current) startAppBookedRideMethods({
  double? pickupLat,
  double? pickupLng,
}) {
  final scope = AppScope.instance;
  final config = scope.riderConfig.forPickup(pickupLat, pickupLng);
  return startBookedRideMethods(
    offer: (method) async => methodOfferIn(await config, method),
    cards: () async {
      await scope.savedCards.load();
      return scope.savedCards.usable();
    },
    walletReady: (method) async {
      final zoneId = (await config).zoneId;
      final key = (await ApiWalletAgreementRepository(
        api: scope.api,
      ).read(method: method, zoneId: zoneId)).publishableKey;
      return platformPayAvailableWithKey(key);
    },
    platform: defaultTargetPlatform,
  );
}

/// What the rider owes for earlier card rides in [currency] (GET /wallet
/// `cardDebt.total`; a disputed debt is not in it).
Future<Money?> appRideCardDebt(String currency) async {
  final wallet = AppScope.instance.walletController.forCurrency(currency);
  return wallet.available ? (await wallet.loadShown()).cardDebt?.total : null;
}
