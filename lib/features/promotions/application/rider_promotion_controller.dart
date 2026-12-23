import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/promotions/data/rider_promotion_repository.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';

export 'package:movera_rider/features/promotions/domain/rider_promotion.dart';

/// Holds the rider's active promotion for Home and the ride categories.
class RiderPromotionController extends ValueNotifier<RiderPromotion?> {
  RiderPromotionController(ApiClient api, {DateTime Function()? clock})
    : _repository = RiderPromotionRepository(api),
      _clock = clock ?? DateTime.now,
      super(null);

  final RiderPromotionRepository _repository;
  final DateTime Function() _clock;

  /// The promotion to show right now, or null.
  RiderPromotion? get active {
    final promotion = value;
    if (promotion == null || !promotion.isActiveAt(_clock())) return null;
    return promotion;
  }

  /// A failed lookup keeps the promotion last read (rider-r5-22); the
  /// quoted prices stay the server's either way.
  Future<void> refresh() async {
    final signIn = _signIn;
    try {
      final next = await _repository.fetchActive();
      // A promotion asked before a sign-out is not the next rider's
      // (L-LATE-ANSWERS-ALL); two reads of the same rider both show it.
      if (signIn != _signIn) return;
      _own = true;
      try {
        value = next;
      } finally {
        _own = false;
      }
    } catch (_) {
      // Unreachable or refused: keep what the rider was already shown.
    }
  }

  /// Raised by every write that is not a [refresh] answer: the sign-out
  /// sets `value = null` (UserDataWipe.resetInMemory).
  int _signIn = 0;
  bool _own = false;

  @override
  set value(RiderPromotion? next) {
    if (!_own) _signIn++;
    super.value = next;
  }
}
