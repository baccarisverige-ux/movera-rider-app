import 'dart:async';

import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';

export 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';

/// A claim in memory, for tests and pictures until 0.18.258.
class FakeCleaningFeeRepository implements CleaningFeeRepository {
  FakeCleaningFeeRepository(this._claim);

  CleaningFeeClaim _claim;
  int payCalls = 0;
  int disagreeCalls = 0;

  /// The next answer to Pay.
  CleaningFeePayResult nextPay = CleaningFeePayResult.paid;

  /// The next answer to I don't agree.
  bool nextDisagree = true;

  /// Holds every answer until [release] (a slow line).
  bool hold = false;
  Completer<void>? _gate;

  void release() {
    hold = false;
    _gate?.complete();
    _gate = null;
  }

  Future<void> _wait() async {
    if (!hold) return;
    await (_gate ??= Completer<void>()).future;
  }

  @override
  Future<CleaningFeeClaim> claim(String claimId) async {
    await _wait();
    return _claim;
  }

  @override
  Future<CleaningFeePayResult> pay(String claimId) async {
    payCalls++;
    await _wait();
    if (nextPay == CleaningFeePayResult.paid) {
      _claim = _with(CleaningFeeState.paid);
    }
    return nextPay;
  }

  @override
  Future<bool> disagree(String claimId) async {
    disagreeCalls++;
    await _wait();
    if (nextDisagree) _claim = _with(CleaningFeeState.disagreed);
    return nextDisagree;
  }

  CleaningFeeClaim _with(CleaningFeeState state) => CleaningFeeClaim(
    id: _claim.id,
    tripId: _claim.tripId,
    amount: _claim.amount,
    rideEndedAt: _claim.rideEndedAt,
    driverFirstName: _claim.driverFirstName,
    photoUrls: _claim.photoUrls,
    supportChecked: _claim.supportChecked,
    answerBy: _claim.answerBy,
    state: state,
  );
}
