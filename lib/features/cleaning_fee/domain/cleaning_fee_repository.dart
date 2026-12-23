import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';

/// The answer to Pay.
enum CleaningFeePayResult { paid, failed }

/// J23b: the rider's side of a cleaning claim. Only the rider's own tap
/// sends [pay] or [disagree]; nothing here charges by itself.
///
/// The server's routes come with contract 0.18.258; until it is frozen only
/// [FakeCleaningFeeRepository] exists and the page is linked nowhere.
abstract interface class CleaningFeeRepository {
  Future<CleaningFeeClaim> claim(String claimId);

  /// Pays the claim now with the rider's card (one charge; the same claim
  /// paid twice is the server's to refuse).
  Future<CleaningFeePayResult> pay(String claimId);

  /// "I don't agree": support looks at it again; nothing is charged.
  Future<bool> disagree(String claimId);
}
