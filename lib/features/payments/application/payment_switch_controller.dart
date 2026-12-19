import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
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

  /// 409 `trip_ended` / `invalid_transition`: the ride has ended.
  ended,

  /// 409 `version_mismatch`: the ride changed; read it again.
  stale,

  /// No answer.
  network,

  /// An answer with a reason this screen does not know (e.g. a 500).
  unknown,
}

class PaymentSwitchException implements Exception {
  const PaymentSwitchException(this.failure, {this.paymentIntentId});

  final PaymentSwitchFailure failure;

  /// With [PaymentSwitchFailure.bankCheck]: the intent to confirm.
  final String? paymentIntentId;

  /// The words shown on the list (contract `errorTexts`).
  String message(AppLocalizations l10n) => switch (failure) {
    PaymentSwitchFailure.locked => l10n.paymentSwitchLocked,
    PaymentSwitchFailure.notAvailable => l10n.paymentMethodNotAvailable,
    PaymentSwitchFailure.off => l10n.paymentMethodOff,
    PaymentSwitchFailure.declined => l10n.paymentSwitchDeclined,
    PaymentSwitchFailure.bankCheck => l10n.paymentSwitchBankCheck,
    PaymentSwitchFailure.limit => l10n.paymentSwitchLimit,
    PaymentSwitchFailure.ended => l10n.notificationRideEnded,
    PaymentSwitchFailure.stale || PaymentSwitchFailure.unknown => l10n.tryAgain,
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
class PaymentSwitchController {
  PaymentSwitchController({required ApiClient api, RideSession? session})
    : _api = api,
      _session = session;

  final ApiClient _api;
  final RideSession? _session;
  Future<Map<String, dynamic>>? _inFlight;

  /// The PATCH body; nothing else (never `routeQuoteId` or `pickup`).
  static Map<String, dynamic> bodyFor({
    int? expectedVersion,
    required String paymentMethod,
    String? paymentMethodId,
  }) => {
    'expectedVersion': ?expectedVersion,
    'paymentMethod': paymentMethod,
    'paymentMethodId': ?paymentMethodId,
  };

  /// Sends the switch and returns the new projection. Throws
  /// [PaymentSwitchException]. A second call while one is running gets the
  /// same answer (one request on a double tap).
  Future<Map<String, dynamic>> switchMethod({
    required String tripId,
    required String paymentMethod,
    String? paymentMethodId,
  }) {
    final running = _inFlight;
    if (running != null) return running;
    final call = _send(tripId, paymentMethod, paymentMethodId);
    _inFlight = call;
    return call.whenComplete(() => _inFlight = null);
  }

  Future<Map<String, dynamic>> _send(
    String tripId,
    String paymentMethod,
    String? paymentMethodId,
  ) async {
    final version = _session?.projectionVersionOf(tripId);
    try {
      final response = await _api.patch(
        _api.tripPath(tripId),
        body: bodyFor(
          expectedVersion: version,
          paymentMethod: paymentMethod,
          paymentMethodId: paymentMethodId,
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
    return PaymentSwitchException(failure, paymentIntentId: intent);
  }
}
