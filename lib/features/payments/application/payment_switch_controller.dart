import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/wallet/domain/rider_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Why a switch of the ride's payment method was refused. On every one the
/// ride keeps its old method.
enum PaymentSwitchFailure {
  /// 400 `payment_method_locked`: a card / Apple Pay / Google Pay ride
  /// cannot go back to Pay in car (contract `cardPayments.methodLocked`).
  locked,

  /// 400 `payment_method_not_available` / `card_not_found`.
  notAvailable,

  /// 400 `payment_method_off`: the method is switched off in the zone.
  off,

  /// 402 `payment_declined`.
  declined,

  /// 402 `payment_action_required`: the bank check (3-D Secure, Layer 2).
  bankCheck,

  /// 409 `payment_switch_limit` (contract `cardPayments.switchLimit`).
  limit,

  /// 409 `card_hold_changed` (contract 0.18.247): the hold would be higher
  /// than she saw; nothing is held.
  holdChanged,

  /// 409 `rider_debt_above_max` (contract `debtModel.maxRiderDebt`): a booked
  /// card ride cannot move to pay in the car while she owes too much.
  debtAboveMax,

  /// 409 `trip_ended` / `invalid_transition`: the ride has ended.
  ended,

  /// 409 `version_mismatch`: the ride changed; read it again.
  stale,

  /// No answer.
  network,

  /// Layer 2: the rider closed the bank check or the wallet sheet. Nothing
  /// changed; the host shows no message.
  cancelled,

  /// An answer with a reason this screen does not know (e.g. a 500).
  unknown,
}

class PaymentSwitchException implements Exception {
  const PaymentSwitchException(
    this.failure, {
    this.paymentIntentId,
    this.holdMinor,
    this.words,
  });

  final PaymentSwitchFailure failure;

  /// With [PaymentSwitchFailure.bankCheck]: the intent to confirm.
  final String? paymentIntentId;

  /// With [PaymentSwitchFailure.holdChanged]: the new hold, minor units.
  final int? holdMinor;

  /// With [PaymentSwitchFailure.debtAboveMax]: the booking's own words.
  final String? words;

  /// The words shown on the list (contract `errorTexts`). [keepsMethod]
  /// false: a card renewal's confirm, where a refusal can move the ride to
  /// pay in car, so "keeps its payment method" would be wrong there.
  String message(AppLocalizations l10n, {bool keepsMethod = true}) =>
      switch (failure) {
        PaymentSwitchFailure.locked => l10n.paymentSwitchLocked,
        PaymentSwitchFailure.notAvailable => l10n.paymentMethodNotAvailable,
        PaymentSwitchFailure.off => l10n.paymentMethodOff,
        // 0.18.252 (cardPayments.switchDeclined): a refused change keeps the
        // ride's method, and says so after the declined words.
        PaymentSwitchFailure.declined when !keepsMethod =>
          l10n.paymentSwitchDeclined,
        PaymentSwitchFailure.declined =>
          '${l10n.paymentSwitchDeclined} ${l10n.paymentSwitchKeepsMethod}',
        PaymentSwitchFailure.bankCheck => l10n.paymentSwitchBankCheck,
        PaymentSwitchFailure.limit => l10n.paymentSwitchLimit,
        PaymentSwitchFailure.holdChanged => l10n.cardHoldChanged,
        PaymentSwitchFailure.debtAboveMax => words ?? l10n.tryAgain,
        PaymentSwitchFailure.ended => l10n.notificationRideEnded,
        PaymentSwitchFailure.stale ||
        PaymentSwitchFailure.cancelled ||
        PaymentSwitchFailure.unknown => l10n.tryAgain,
        PaymentSwitchFailure.network => l10n.apiUnreachable,
      };

  @override
  String toString() => 'PaymentSwitchException($failure)';
}

/// Mock-up (a) v5, Layer 1: changes the payment method of a booked ride
/// with `PATCH /trips/{id}` `{expectedVersion, paymentMethod,
/// paymentMethodId?}` alone (contract `cardPayments.switchMethod`, server
/// `src/payments/switchMethod.ts`). Same pattern as
/// `PickupMoveController`. No dependency on any list screen.
///
/// Layer 2 (W2 plan section 7): with a [confirmer], a 402
/// `payment_action_required` runs the bank check and sends the PATCH once
/// more with paymentMethodId = the pi_; with a [walletSheet], [switchTo] an
/// Apple Pay / Google Pay brand first gets a pm_ from the wallet sheet.
class PaymentSwitchController {
  PaymentSwitchController({
    required ApiClient api,
    RideSession? session,
    CardActionConfirmer? confirmer,
    PlatformPaySheet? walletSheet,
  }) : _api = api,
       _session = session,
       _confirmer = confirmer,
       _walletSheet = walletSheet;

  final ApiClient _api;
  final RideSession? _session;
  final CardActionConfirmer? _confirmer;
  final PlatformPaySheet? _walletSheet;
  Future<Map<String, dynamic>>? _inFlight;

  /// The PATCH body; nothing else (never `routeQuoteId` or `pickup`).
  static Map<String, dynamic> bodyFor({
    int? expectedVersion,
    required String paymentMethod,
    String? paymentMethodId,
    Money? cardHoldShown,
  }) => {
    'expectedVersion': ?expectedVersion,
    'paymentMethod': paymentMethod,
    'paymentMethodId': ?paymentMethodId,
    // Only when the ride named the amount she saw (contract 0.18.247).
    'cardHoldShown': ?cardHoldShown?.toJson(),
  };

  /// Sends the switch and returns the new projection. Throws
  /// [PaymentSwitchException]. A second call while one is running gets the
  /// same answer (one request on a double tap).
  Future<Map<String, dynamic>> switchMethod({
    required String tripId,
    required String paymentMethod,
    String? paymentMethodId,
    Money? cardHoldShown,
  }) {
    final running = _inFlight;
    if (running != null) return running;
    final call = _send(tripId, paymentMethod, paymentMethodId, cardHoldShown);
    _inFlight = call;
    return call.whenComplete(() => _inFlight = null);
  }

  /// Switches to an app brand (`cash`, `card:<pm>`, `apple`,
  /// `google_pay`). A wallet brand opens the wallet sheet with the contract
  /// `walletSheet.label` and [price] (the ride's current price) first.
  Future<Map<String, dynamic>> switchTo({
    required String tripId,
    required String brand,
    Money? price,
    Money? cardHoldShown,
  }) async {
    final value = PaymentDefault.fromBrand(brand);
    var id = value.paymentMethodId;
    if (value.method == 'apple_pay' || value.method == 'google_pay') {
      id = await _walletPaymentMethod(price);
    }
    return switchMethod(
      tripId: tripId,
      paymentMethod: value.method,
      paymentMethodId: id,
      cardHoldShown: CardHold.shownFor(brand, cardHoldShown),
    );
  }

  Future<String> _walletPaymentMethod(Money? price) async {
    final sheet = _walletSheet;
    if (sheet == null || price == null) {
      throw const PaymentSwitchException(PaymentSwitchFailure.notAvailable);
    }
    final result = await sheet.paymentMethodFor(
      amount: price,
      // Contract walletSheet.label in the app language (W1 platform_pay).
      label: L10n.current.walletSheetLabel,
      currency: price.currency,
    );
    return switch (result) {
      PlatformPaySucceeded(:final paymentMethodId) => paymentMethodId,
      PlatformPayCancelled() => throw const PaymentSwitchException(
        PaymentSwitchFailure.cancelled,
      ),
      PlatformPayUnavailable() => throw const PaymentSwitchException(
        PaymentSwitchFailure.notAvailable,
      ),
      PlatformPayFailed() => throw const PaymentSwitchException(
        PaymentSwitchFailure.unknown,
      ),
    };
  }

  Future<Map<String, dynamic>> _send(
    String tripId,
    String paymentMethod,
    String? paymentMethodId,
    Money? shown,
  ) async {
    try {
      return await _patch(tripId, paymentMethod, paymentMethodId, shown);
    } on PaymentSwitchException catch (error) {
      final confirmer = _confirmer;
      final intent = error.paymentIntentId;
      if (error.failure != PaymentSwitchFailure.bankCheck ||
          confirmer == null ||
          intent == null ||
          intent.isEmpty) {
        rethrow;
      }
      final CardActionResult result;
      try {
        result = await confirmer.confirm(intent);
      } catch (_) {
        throw const PaymentSwitchException(PaymentSwitchFailure.unknown);
      }
      switch (result) {
        case CardActionSucceeded():
          // Once more, with the confirmed intent (no third try).
          return _patch(tripId, paymentMethod, intent, shown);
        case CardActionFailed():
          throw const PaymentSwitchException(PaymentSwitchFailure.declined);
        case CardActionCancelledByRider():
          throw const PaymentSwitchException(PaymentSwitchFailure.cancelled);
        case CardActionCouldNotStart():
          throw const PaymentSwitchException(PaymentSwitchFailure.unknown);
      }
    }
  }

  Future<Map<String, dynamic>> _patch(
    String tripId,
    String paymentMethod,
    String? paymentMethodId,
    Money? shown,
  ) async {
    final version = _session?.projectionVersionOf(tripId);
    try {
      final response = await _api.patch(
        _api.tripPath(tripId),
        body: bodyFor(
          expectedVersion: version,
          paymentMethod: paymentMethod,
          paymentMethodId: paymentMethodId,
          cardHoldShown: shown,
        ),
      );
      _session?.observeProjection(response);
      final projection = response['projection'] ?? response['ride'] ?? response;
      return projection is Map
          ? Map<String, dynamic>.from(projection)
          : <String, dynamic>{};
    } on ApiError catch (error) {
      _session?.observeProjection(error.projection);
      throw translate(error);
    } catch (_) {
      throw const PaymentSwitchException(PaymentSwitchFailure.network);
    }
  }

  static PaymentSwitchException translate(ApiError error) {
    if (error.isVersionMismatch) {
      return const PaymentSwitchException(PaymentSwitchFailure.stale);
    }
    final failure = switch (error.detail) {
      'payment_method_locked' => PaymentSwitchFailure.locked,
      'payment_method_not_available' ||
      'card_not_found' => PaymentSwitchFailure.notAvailable,
      'payment_method_off' => PaymentSwitchFailure.off,
      'payment_declined' => PaymentSwitchFailure.declined,
      'payment_action_required' => PaymentSwitchFailure.bankCheck,
      'payment_switch_limit' => PaymentSwitchFailure.limit,
      'card_hold_changed' => PaymentSwitchFailure.holdChanged,
      RiderDebtRefusal.reason => PaymentSwitchFailure.debtAboveMax,
      'trip_ended' || 'invalid_transition' => PaymentSwitchFailure.ended,
      _ => PaymentSwitchFailure.unknown,
    };
    String? intent;
    if (failure == PaymentSwitchFailure.bankCheck) {
      for (final line in error.details ?? const <String>[]) {
        final value = line.trim();
        if (value.startsWith('paymentIntentId:')) {
          // The server's and the contract's form.
          intent = value.substring('paymentIntentId:'.length).trim();
        } else if (value.startsWith('paymentIntentId=')) {
          intent = value.substring('paymentIntentId='.length);
        } else if (value.startsWith('pi_')) {
          intent = value;
        }
      }
    }
    int? hold;
    if (failure == PaymentSwitchFailure.holdChanged) {
      for (final line in error.details ?? const <String>[]) {
        final found = RegExp(r'^cardHold[:=](\d+)$').firstMatch(line.trim());
        if (found != null) hold = int.tryParse(found.group(1)!);
      }
    }
    return PaymentSwitchException(
      failure,
      paymentIntentId: intent,
      holdMinor: hold,
      words: RiderDebtRefusal.messageOf(error),
    );
  }
}

/// The app's switch controller: the ride session's version, the Stripe
/// bank check, the Apple Pay / Google Pay sheet (none on the web).
PaymentSwitchController appPaymentSwitchController() {
  final scope = AppScope.instance;
  return paymentSwitchControllerFor(scope.api, scope.ride);
}

/// The app's switch on [api] and [session] (its `expectedVersion`).
PaymentSwitchController paymentSwitchControllerFor(
  ApiClient api,
  RideSession session,
) {
  return PaymentSwitchController(
    api: api,
    session: session,
    confirmer: StripeCardActionConfirmer(api: api),
    walletSheet: kIsWeb ? FakePlatformPaySheet.web() : StripePlatformPaySheet(),
  );
}
