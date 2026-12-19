import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';

/// W2 switch Layer 2 (mock-up (a) v5, plan section 7): the host of a BOOKED
/// ride's Payment row (searching, driver on the way, in trip). Opens
/// [PaymentScreenPage] in confirm mode (not `PayWithPage`, which stays,
/// Rule 21) with the ride's own methods, Pay in car locked on a card /
/// Apple Pay / Google Pay ride. Answers the new brand after the server took
/// the switch, null when nothing changed.
///
/// - [current]: the ride's method now (app brand: `cash`, `card:<pm>`,
///   `apple`, `google_pay`).
/// - [methods]: what the ride can select (its trip zone, flags, cards).
/// - [price]: the ride's current price (the wallet sheet's amount).
abstract final class RidePaymentSwitch {
  static bool _isCardRide(String brand) =>
      brand == 'apple' ||
      brand == 'apple_pay' ||
      brand == 'google_pay' ||
      brand.startsWith('card');

  static Future<String?> open(
    BuildContext context, {
    required String tripId,
    required String current,
    required RideMethods Function() methods,
    Money? price,
    PaymentScreenController? controller,
    PaymentSwitchController? switcher,
    Future<Money?> Function()? shownBalance,
  }) {
    final sheet =
        controller ??
        appPaymentScreenController(
          shownBalance: shownBalance ?? () async => null,
          ride: methods,
        );
    final send = switcher ?? appPaymentSwitchController();
    return PaymentScreenPage.open(
      context,
      controller: sheet,
      confirm: PaymentSwitchConfirm(
        current: current,
        cashLocked: _isCardRide(current),
        onConfirm: (brand) async {
          await send.switchTo(tripId: tripId, brand: brand, price: price);
        },
      ),
    );
  }
}

/// The app's switch controller: the ride session's version, the Stripe
/// bank check, the Apple Pay / Google Pay sheet (none on the web).
PaymentSwitchController appPaymentSwitchController() {
  final scope = AppScope.instance;
  return PaymentSwitchController(
    api: scope.api,
    session: scope.ride,
    confirmer: StripeCardActionConfirmer(api: scope.api),
    walletSheet: kIsWeb ? FakePlatformPaySheet.web() : StripePlatformPaySheet(),
  );
}
