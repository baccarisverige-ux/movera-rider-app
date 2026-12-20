import 'package:flutter/widgets.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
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
    ValueChanged<Map<String, dynamic>>? onProjection,
    Future<void> Function()? onStale,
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
          try {
            final projection = await send.switchTo(
              tripId: tripId,
              brand: brand,
              price: price,
            );
            onProjection?.call(projection);
          } on PaymentSwitchException catch (error) {
            // The ride changed or no answer came: read it again so the
            // screens show what the server has.
            if (error.failure == PaymentSwitchFailure.stale ||
                error.failure == PaymentSwitchFailure.network) {
              await onStale?.call();
            }
            rethrow;
          }
        },
      ),
    );
  }
}

/// The booked-ride screens' opener (finding drivers, driver on the way, in
/// trip). First reads the ride again so the list starts from the server's
/// method (the projection is the truth), then opens the switch with
/// [price] (what the rider pays now). After a switch [method] takes the
/// server's answer; after a stale or network answer the ride is read again.
/// [ended] = no switch (the hosts also show the row without a tap).
Future<void> changeRidePayment(
  BuildContext context, {
  required String? tripId,
  required RidePaymentMethod method,
  required Money? price,
  bool Function()? ended,
  Future<RideMethods> Function(String current)? loadMethods,
  PaymentScreenController Function(RideMethods methods)? controller,
  PaymentSwitchController? switcher,
  Future<void> Function()? reread,
}) async {
  final id = tripId?.trim() ?? '';
  if (id.isEmpty || (ended?.call() ?? false)) return;
  final read = reread ?? () => appRereadRidePayment(id, method);
  await read();
  final methods = await (loadMethods ?? appBookedRideMethods)(method.value);
  if (!context.mounted || (ended?.call() ?? false)) return;
  var fromServer = false;
  final brand = await RidePaymentSwitch.open(
    context,
    tripId: id,
    current: method.value,
    methods: () => methods,
    price: price,
    controller: controller?.call(methods),
    switcher: switcher,
    onProjection: (projection) =>
        fromServer = method.observeProjection(projection),
    onStale: read,
  );
  // The projection's method wins; an answer without one: the chosen brand.
  if (brand != null && !fromServer) method.value = brand;
}
