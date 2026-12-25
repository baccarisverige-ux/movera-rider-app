import 'package:movera_rider/core/contracts/money.dart';

/// What the Apple Pay / Google Pay sheet gave for a dearer change of a ride:
/// [paymentMethodId] set = approved; [cancelled] = the rider closed it;
/// neither = no sheet here, or it failed.
typedef WalletApprovalAnswer = ({String? paymentMethodId, bool cancelled});

/// Opens the sheet of [method] (`apple_pay` / `google_pay`) for the ride's
/// NEW [total]. The pickup names the zone whose public key Stripe needs.
typedef WalletRideApproval =
    Future<WalletApprovalAnswer> Function({
      required String method,
      required Money total,
      double? pickupLat,
      double? pickupLng,
    });

/// The rider closed the sheet: nothing is sent and nothing is said.
class WalletApprovalClosed implements Exception {
  const WalletApprovalClosed();
}
