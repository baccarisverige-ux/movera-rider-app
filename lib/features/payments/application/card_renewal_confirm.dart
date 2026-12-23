import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// Decision 122, "Confirm card" (contract cardPayments.holdReconfirm): the
/// same card again on a booked ride. Supervisor NO (leading 06:27): the
/// ride is read first, as changeRidePayment does, so the PATCH carries its
/// expectedVersion and the server's own card; a failure is told.
class CardRenewalConfirm {
  CardRenewalConfirm({required ApiClient api, required RideSession session})
    : _api = api,
      _session = session;

  /// The app's API and ride session.
  factory CardRenewalConfirm.app() => CardRenewalConfirm(
    api: AppScope.instance.api,
    session: AppScope.instance.ride,
  );

  final ApiClient _api;
  final RideSession _session;

  /// Null when done (or nothing to confirm), else the words to show: the
  /// switch's own (PaymentSwitchException.message), tryAgain when the ride
  /// cannot be read. A failed read sends no PATCH; a cancelled bank check
  /// shows nothing.
  Future<String?> run({
    required String tripId,
    required String label,
    required String brand,
    required Money? price,
    required AppLocalizations l10n,
    void Function()? onConfirmed,
  }) async {
    final method = RidePaymentMethod(label: label, id: brand);
    final read = await method.reread(_api, tripId, session: _session);
    if (!read || _session.projectionVersionOf(tripId) == null) {
      return l10n.tryAgain;
    }
    final current = method.value;
    // Not a card ride any more: nothing to confirm; the read shows it.
    if (!RidePaymentMethod.isCardRide(current)) return null;
    try {
      await paymentSwitchControllerFor(
        _api,
        _session,
      ).switchTo(tripId: tripId, brand: current, price: price);
      onConfirmed?.call();
      return null;
    } on PaymentSwitchException catch (error) {
      return error.failure == PaymentSwitchFailure.cancelled
          ? null
          : error.message(l10n, keepsMethod: false);
    }
  }
}
