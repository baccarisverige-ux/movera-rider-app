import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/ride_payment_switch_wiring.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/presentation/confirm_change_button.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/ride_selection/presentation/card_debt_quote_line.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';

/// W2 switch Layer 2 (mock-up (a) v5, plan section 7): the host of a BOOKED
/// ride's Payment row (searching, driver on the way, in trip). Opens
/// [PaymentScreenPage] in confirm mode (not `PayWithPage`, which stays,
/// Rule 21) with the ride's own methods, Pay in car locked on a card /
/// Apple Pay / Google Pay ride (contract 0.18.277: not on a ride booked for
/// later until 2 hours before pickup). Answers the new brand after the server took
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

  /// Pay in car is locked on a card ride, but not on one booked for later
  /// that may still be changed to it (`TripProjection.payInCarUntil`).
  static bool _locksCash(String brand, RidePaymentMethod? live) =>
      _isCardRide(brand) && (live?.locksPayInCar(brand) ?? true);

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
    bool? cashLocked,
    Money? cardDebt,
    RidePaymentMethod? live,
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
      confirm: ridePaymentConfirm(
        current: current,
        cashLocked: cashLocked ?? _locksCash(current, live),
        cardDebt: cardDebt,
        live: live,
        locksCash: (brand) => _locksCash(brand, live),
        holdFor: (brand) => CardHold.shownFor(brand, live?.switchCardHold),
        onConfirm: (brand) async {
          try {
            final projection = await send.switchTo(
              tripId: tripId,
              brand: brand,
              price: price,
              cardHoldShown: live?.switchCardHold,
            );
            onProjection?.call(projection);
          } on PaymentSwitchException catch (error) {
            // The ride changed or no answer came: read it again so the
            // screens show what the server has.
            if (error.failure == PaymentSwitchFailure.stale ||
                error.failure == PaymentSwitchFailure.network) {
              await onStale?.call();
            }
            // The new amount is shown and she confirms again. Not named:
            // no amount is shown any more, the ride is read again.
            if (error.failure == PaymentSwitchFailure.holdChanged) {
              final shown = live?.switchCardHold;
              final now = error.holdMinor;
              if (shown == null || now == null || now <= 0) {
                await onStale?.call();
              } else {
                live!.switchCardHold = Money(now, shown.currency);
              }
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
/// [walletAmountMinor]: the part the Movera balance pays; the wallet sheet
/// shows the rest. [pickupLat] / [pickupLng]: the trip's pickup (its zone
/// decides the methods). When the first read fails and the method is not a
/// known brand, Pay in car is locked (never offered blind). The reads that
/// do not need the ride (zone, wallet, cards, debt) run beside its read.
/// [onOpen]: called when the page opens.
Future<void> changeRidePayment(
  BuildContext context, {
  required String? tripId,
  required RidePaymentMethod method,
  required Money? price,
  int walletAmountMinor = 0,
  double? pickupLat,
  double? pickupLng,
  bool Function()? ended,
  Future<RideMethods> Function(String current)? loadMethods,
  PaymentScreenController Function(RideMethods methods)? controller,
  PaymentSwitchController? switcher,
  Future<bool> Function()? reread,
  Future<Money?> Function(String currency)? cardDebt,
  // A ride booked for later offers fewer methods; its own always stays.
  bool Function(String brand)? offers,
  VoidCallback? onOpen,
}) async {
  final id = tripId?.trim() ?? '';
  if (id.isEmpty || (ended?.call() ?? false)) return;
  final read = reread ?? () => appRereadRidePayment(id, method);
  final debt = _cardDebt(cardDebt ?? appRideCardDebt, price?.currency);
  final list =
      loadMethods ??
      startAppBookedRideMethods(pickupLat: pickupLat, pickupLng: pickupLng);
  final readOk = await read();
  // The server's method is known now: the list starts from it.
  final listed = await list(method.value);
  final owed = await debt;
  final methods = offers == null
      ? listed
      : RideMethods(
          selectable: [
            for (final brand in listed.selectable)
              if (brand == listed.current || offers(brand)) brand,
          ],
          current: listed.current,
          cardsRead: listed.cardsRead,
        );
  if (!context.mounted || (ended?.call() ?? false)) return;
  onOpen?.call();
  var fromServer = false;
  final brand = await RidePaymentSwitch.open(
    context,
    tripId: id,
    current: method.value,
    methods: () => methods.withCurrent(method.value),
    live: method,
    price: price == null ? null : walletRest(price, walletAmountMinor),
    cashLocked: !readOk && !method.isBrand ? true : null,
    controller: controller?.call(methods),
    switcher: switcher,
    onProjection: (projection) =>
        fromServer = method.observeProjection(projection),
    onStale: read,
    cardDebt: owed,
  );
  // The projection's method wins; an answer without one: the chosen brand.
  if (brand != null && !fromServer) method.value = brand;
}

/// The unpaid card rides in the ride's [currency]; null when there are none
/// or they cannot be read (the change itself never waits on an error).
Future<Money?> _cardDebt(
  Future<Money?> Function(String currency) read,
  String? currency,
) async {
  if (currency == null) return null;
  try {
    final debt = await read(currency);
    return debt == null || debt.amountMinor <= 0 ? null : debt;
  } catch (error) {
    AppLog.warning(
      'ride_payment_switch.card_debt_read_failed',
      extra: {'error': '$error'},
    );
    return null;
  }
}

/// "Search again" after a refused payment: the booked ride's Payment screen
/// for the NEW ride. The ended ride is not changed on the server (nothing is
/// sent), so Pay in car is not locked. The pick becomes [method]'s value.
Future<void> pickMethodForNewRide(
  BuildContext context, {
  required RidePaymentMethod method,
  required LatLng pickup,
}) async {
  final methods = await appBookedRideMethods(
    method.value,
    pickupLat: pickup.latitude,
    pickupLng: pickup.longitude,
  );
  if (!context.mounted) return;
  final brand = await PaymentScreenPage.open(
    context,
    controller: appPaymentScreenController(
      shownBalance: () async => null,
      ride: () => methods,
    ),
    confirm: ridePaymentConfirm(current: method.value, onConfirm: (_) async {}),
  );
  if (brand != null) method.value = brand;
}

/// The confirm mode of [PaymentScreenPage] with the animated button and the
/// contract words of a refusal (cancelled: nothing shown).
PaymentSwitchConfirm ridePaymentConfirm({
  required String current,
  required Future<void> Function(String brand) onConfirm,
  bool cashLocked = false,
  Money? cardDebt,
  ValueListenable<String>? live,
  bool Function(String brand)? locksCash,
  Money? Function(String brand)? holdFor,
}) => PaymentSwitchConfirm(
  holdFor: holdFor,
  live: live,
  locksCash: locksCash,
  current: current,
  cashLocked: cashLocked,
  debtLine: (brand) => switch (cardDebtForMethod(brand, cardDebt)) {
    final debt? => Padding(
      key: const ValueKey('payment-switch-card-debt'),
      padding: const EdgeInsets.only(bottom: 10),
      child: CardDebtQuoteLine(rideId: 'payment-switch', debt: debt),
    ),
    null => null,
  },
  onConfirm: onConfirm,
  errorText: (error, l10n) => error is PaymentSwitchException
      ? (error.failure == PaymentSwitchFailure.cancelled
            ? null
            : error.message(l10n))
      : l10n.tryAgain,
  button:
      ({
        required enabled,
        required onConfirm,
        required onBusy,
        required onError,
        required onDone,
      }) => ConfirmChangeButton(
        key: const ValueKey('payment-switch-confirm'),
        enabled: enabled,
        onConfirm: onConfirm,
        onPhase: (phase) => onBusy(phase != ConfirmChangePhase.idle),
        onError: onError,
        onDone: onDone,
      ),
);

/// [price] less the Movera balance part (never below 0).
Money walletRest(Money price, int walletAmountMinor) {
  final rest = price.amountMinor - walletAmountMinor;
  return Money(rest < 0 ? 0 : rest, price.currency);
}
