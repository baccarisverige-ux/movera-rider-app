import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';

/// Contract v0.18.227 step A BUSINESS-ALL-METHODS (contract.json#cardPayments
/// .businessProfile): the `rideProfile` a POST /trips carries. 'business'
/// while the Business switch is on (RideProfileChoice, the one shared value)
/// and the build shows Business; null otherwise, so a personal request
/// carries nothing new. Read at booking time, never cached from a screen.
abstract final class RideProfileWire {
  static Future<String?> now() async {
    if (!AppScope.instance.flags.businessProfile) return null;
    try {
      return await RideProfileChoice.load() ? 'business' : null;
    } catch (_) {
      // A setting that cannot be read never blocks a booking: personal.
      return null;
    }
  }
}
