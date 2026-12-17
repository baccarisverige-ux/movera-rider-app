import 'package:movera_rider/core/api/api_error.dart';

/// Payment screens D-4a (contract.json#cardPayments.hold): a 402 conflict
/// `payment_action_required` names the bank check only in its details,
/// `["paymentIntentId:<pi_...>"]` (never the client secret). The pi_ id, or
/// null when it is missing or not a pi_ id. Never logged.
///
/// Integration: one shared 402-details helper with P3's card_debt_pay_now at
/// the rebase.
String? paymentIntentIdOf(ApiError error) {
  for (final line in error.details ?? const <String>[]) {
    if (!line.startsWith('paymentIntentId:')) continue;
    final id = line.substring('paymentIntentId:'.length).trim();
    if (RegExp(r'^pi_[A-Za-z0-9_]{1,120}$').hasMatch(id)) return id;
  }
  return null;
}
