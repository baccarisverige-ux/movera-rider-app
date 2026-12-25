import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_payment.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart'
    show MethodOffer;
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/payments/presentation/declined/card_attempts_blocked_dialog.dart';
import 'package:movera_rider/features/payments/presentation/declined/declined_sheet.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart'
    deferred as pay_switch;
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// "Search again" pays as Book now does ([BookingPayment]): these are the
/// parts that need the ended ride's screen, the same after "No driver found"
/// and after a no-show or a driver's end.

/// The payment steps of one "Search again" with [brand] from [pickup].
/// [resend]: this same new ride was sent and never answered; its sheet's
/// approval is then kept, so the same request goes under the same key.
BookingPayment searchAgainPayment(
  BookingController booking, {
  required String brand,
  required LatLng pickup,
  required bool Function() isMounted,
  bool resend = false,
}) {
  // Each booking starts clean: no bank check, and no sheet of the ended ride
  // even if that ride's booking was never answered and it was found later.
  booking.clearCardCheck();
  if (!resend) booking.forgetWalletPaymentMethod();
  return BookingPayment(
    booking: booking,
    brand: brand,
    isMounted: isMounted,
    // Stripe's key of the pickup's zone is set here too: after a restart no
    // screen has asked for it yet.
    walletReady: () async {
      try {
        final config = await AppScope.instance.riderConfig.forPickup(
          pickup.latitude,
          pickup.longitude,
        );
        return await booking.walletPayAvailable(
          method: walletWireOf(brand)!,
          zoneId: config.zoneId,
        );
      } catch (_) {
        return false;
      }
    },
  );
}

/// Nothing was booked: what Book now shows for [result], on the ended ride.
/// A method the rider picks becomes [method]; the caller then offers "Search
/// again" once more. [cardDebt]: `Quote.cardDebt` of the new ride.
Future<void> showSearchAgainPaymentStop(
  BuildContext context,
  BookingPaymentResult result, {
  required RidePaymentMethod method,
  required LatLng pickup,
  Money? cardDebt,
}) async {
  switch (result) {
    case BookingPaid() || BookingPaymentClosed():
      return;
    case BookingWalletNotReady():
      await _pickMethod(context, method, pickup, cardDebt);
    case BookingPaymentDeclined():
      final choice = await MoveraSheet.show<DeclinedChoice>(
        context: context,
        builder: (sheet) => DeclinedSheet(
          card: paymentLabelFor(method.label),
          onChoice: (choice) => Navigator.of(sheet).pop(choice),
        ),
      );
      if (choice == DeclinedChoice.changeMethod && context.mounted) {
        await _pickMethod(context, method, pickup, cardDebt);
      }
    case BookingPaymentBlocked():
      final cash = await _cashOffered(pickup);
      if (!context.mounted) return;
      if (await CardAttemptsBlockedDialog.show(context, offerPayInCar: cash)) {
        method.value = 'cash';
      }
  }
}

Future<bool> _cashOffered(LatLng pickup) async {
  try {
    final config = await AppScope.instance.riderConfig.forPickup(
      pickup.latitude,
      pickup.longitude,
    );
    return methodOfferIn(config, 'cash') == MethodOffer.available;
  } catch (_) {
    return false;
  }
}

Future<void> _pickMethod(
  BuildContext context,
  RidePaymentMethod method,
  LatLng pickup,
  Money? cardDebt,
) async {
  if (!await loadPaySwitch(context, pay_switch.loadLibrary)) return;
  if (!context.mounted) return;
  await pay_switch.pickMethodForNewRide(
    context,
    method: method,
    pickup: pickup,
    cardDebt: cardDebt,
  );
}
