// route-eta-2026-12-01 (owner 2026-12-01: the "N min" before booking from the
// nearest available driver, never a constant; reservation drop-off from the
// quote's trip time).
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';

Map<String, dynamic> _quote({Object? pickupEtaSeconds}) => {
  'quoteId': 'q1',
  'categoryId': 'economy',
  'total': {'amountMinor': 12000, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'expiresAt': '2030-01-01T00:00:00Z',
  'tripSeconds': 840,
  'pickupEtaSeconds': ?pickupEtaSeconds,
};

void main() {
  test('the quote carries the server pickup time', () {
    final q = ApiQuoteRepository.contractQuoteOf(
      _quote(pickupEtaSeconds: 250),
    )!;
    expect(q.pickupEtaSeconds, 250);
    expect(q.pickupMinutes, 5);
    expect(q.tripMinutes, 14);
  });

  test('no driver online (null): no pickup minutes, never a constant', () {
    final q = ApiQuoteRepository.contractQuoteOf(_quote())!;
    expect(q.pickupEtaSeconds, isNull);
    expect(q.pickupMinutes, isNull);
  });
}
