// PICKUP-CIRCLE-300 (contract.json#pickupLock.circle.booking): when the
// server does not book the shown quote at a pin moved inside its circle
// (another price area, beyond the circle, or the circle off) it answers
// 400 quote_mismatch with a `pickupLock:` detail; the app then prices the
// pin and books again. A plain quote_mismatch is not that answer.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';

ApiError _error(String? reason, [List<String>? details]) => ApiError(
  code: 'invalid_request',
  message: 'The ride does not match its price. Ask for a new one.',
  statusCode: 400,
  reason: reason,
  details: details,
);

void main() {
  test('quote_mismatch with a pickupLock detail is the circle refusal', () {
    for (final why in ['distance', 'zone', 'airport', 'off']) {
      expect(
        isPickupCircleRefused(_error('quote_mismatch', ['pickupLock:$why'])),
        isTrue,
        reason: why,
      );
    }
  });

  test('a plain quote_mismatch or another reason is not', () {
    expect(isPickupCircleRefused(_error('quote_mismatch')), isFalse);
    expect(
      isPickupCircleRefused(_error('price_changed_ask', ['pickupLock:zone'])),
      isFalse,
    );
    expect(isPickupCircleRefused(StateError('x')), isFalse);
  });
}
