import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';

/// The answer to Pay (contract 0.18.259, frozen 5e7fd96a):
/// 200 = [paid]; 409 cleaning_charging_off / cleaning_no_card /
/// cleaning_claim_settled; 402 payment_declined / payment_action_required;
/// anything else = [failed]. [noAnswer]: the answer was lost (no
/// connection, a timeout, a 5xx): the card may have been charged.
enum CleaningFeePayResult {
  paid,
  chargingOff,
  noCard,
  settled,
  declined,
  actionRequired,
  failed,
  noAnswer;

  static CleaningFeePayResult ofRefusal(int? status, String? reason) =>
      switch ((status, reason)) {
        (409, 'cleaning_charging_off') => chargingOff,
        (409, 'cleaning_no_card') => noCard,
        (409, 'cleaning_claim_settled') => settled,
        (402, 'payment_declined') => declined,
        (402, 'payment_action_required') => actionRequired,
        _ => failed,
      };
}

/// J23b: the rider's side of a cleaning claim. Only the rider's own tap
/// sends [pay] or [disagree]; nothing here charges by itself.
///
/// Routes (0.18.259, frozen): GET /rider/cleaning-claims (only claims
/// support approved at least once); POST /rider/cleaning-claims/{claimId}/pay
/// (the trip's card, else the default card); POST
/// /rider/cleaning-claims/{claimId}/disagree { words? }. Until it is frozen
/// only the fake exists and the page is linked nowhere.
abstract interface class CleaningFeeRepository {
  Future<List<CleaningFeeClaim>> claims();

  Future<CleaningFeePayResult> pay(String claimId);

  /// A claim photo's bytes, read with the rider's sign-in (0.18.259: the
  /// url is a path the rider's token opens); null when it cannot be read.
  Future<List<int>?> photoBytes(String url);

  /// "I don't agree": support looks at it again; nothing is charged.
  Future<bool> disagree(String claimId, {String? words});
}
