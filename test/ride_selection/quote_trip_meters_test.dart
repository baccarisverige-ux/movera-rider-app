import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';

/// Plan your ride step 5a: `Quote.tripMeters` (contract v0.18.163, the road
/// distance the price used) is read into RideQuote; absent from an older
/// server.
Map<String, dynamic> _quote({Object? tripMeters}) => {
  'quoteId': 'qte_tm',
  'categoryId': 'economy',
  'total': {'amountMinor': 21700, 'currency': 'SEK'},
  'fareLines': <Object>[],
  'expiresAt': '2099-01-01T00:00:00Z',
  'pickup': {'lat': 59.33, 'lng': 18.06},
  'dropoff': {'lat': 59.31, 'lng': 18.07},
  'stops': <Object>[],
  'tripSeconds': 900,
  'tripMeters': ?tripMeters,
};

int? _meters(Object? v) =>
    ApiQuoteRepository.contractQuoteOf(_quote(tripMeters: v))!.tripMeters;

void main() {
  test('with tripMeters', () => expect(_meters(4870), 4870));
  test('without tripMeters: null', () => expect(_meters(null), isNull));
  test('a bad value: null', () {
    expect(_meters(-1), isNull);
    expect(_meters('4870'), isNull);
  });
  test('a decimal is rounded', () => expect(_meters(4870.6), 4871));
}
