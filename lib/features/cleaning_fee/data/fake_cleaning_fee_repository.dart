import 'dart:async';

import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_claim.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';

export 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';

/// The server's answers in memory, on the wire names of contract 0.18.259
/// (frozen 5e7fd96a), for tests and pictures.
class FakeCleaningFeeRepository implements CleaningFeeRepository {
  FakeCleaningFeeRepository(List<Map<String, Object?>> wire)
    : _wire = [for (final w in wire) Map<String, Object?>.of(w)];

  final List<Map<String, Object?>> _wire;
  int payCalls = 0;
  int disagreeCalls = 0;
  final List<String?> disagreeWords = [];

  /// The photo urls read, in order.
  final List<String> photosRead = [];

  /// Each photo's bytes by url (missing = cannot be read).
  final Map<String, List<int>> photos = {};

  /// The next refusal of Pay, as the server sends it (null = 200).
  (int, String)? nextPayRefusal;

  /// The next Pay's answer is lost ([CleaningFeePayResult.noAnswer]); with
  /// [lostPayCharges] the card was charged all the same.
  bool nextPayLost = false;
  bool lostPayCharges = false;

  /// How often the claims were read.
  int claimsCalls = 0;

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
  Future<List<CleaningFeeClaim>> claims() async {
    claimsCalls++;
    await _wait();
    return [for (final w in _wire) ?CleaningFeeClaim.fromWire(w)];
  }

  @override
  Future<List<int>?> photoBytes(String url) async {
    photosRead.add(url);
    return photos[url];
  }

  @override
  Future<CleaningFeePayResult> pay(String claimId) async {
    payCalls++;
    await _wait();
    if (nextPayLost) {
      nextPayLost = false;
      if (lostPayCharges) _set(claimId, 'paid');
      return CleaningFeePayResult.noAnswer;
    }
    final refusal = nextPayRefusal;
    if (refusal != null) {
      return CleaningFeePayResult.ofRefusal(refusal.$1, refusal.$2);
    }
    _set(claimId, 'paid');
    return CleaningFeePayResult.paid;
  }

  @override
  Future<bool> disagree(String claimId, {String? words}) async {
    disagreeCalls++;
    disagreeWords.add(words);
    await _wait();
    if (nextDisagree) _set(claimId, 'disagreed');
    return nextDisagree;
  }

  void _set(String claimId, String state) {
    for (final w in _wire) {
      if (w['claimId'] == claimId) w['state'] = state;
    }
  }
}
