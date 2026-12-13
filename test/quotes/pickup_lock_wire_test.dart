import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';

/// v0.18.222 PICKUP-LOCK (contract.json#pickupLock): the rider sends
/// QuoteRequest.lockFromQuoteId with a pin moved on the confirm sheet and
/// reads Quote.priceLock { rootQuoteId, meters, maxMeters, result }.
const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

void main() {
  late List<Map<String, dynamic>> bodies;
  Object? priceLock;

  ApiQuoteRepository repository() {
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      bodies.add(body);
      return http.Response(
        jsonEncode({
          'quotes': [
            {
              'quoteId': 'qte_${bodies.length}',
              'categoryId': 'economy',
              'total': {'amountMinor': 24500, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
              'priceLock': ?priceLock,
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final api = ApiClient(client: client, env: _staging);
    expect(api.contractWire, isTrue);
    return ApiQuoteRepository(api: api);
  }

  setUp(() {
    bodies = [];
    priceLock = null;
  });

  Future<RideQuote> ask(ApiQuoteRepository quotes, {String? lockFrom}) =>
      quotes.quote(
        rideType: 'economy',
        distanceMeters: 2000,
        pickupPoint: const GeoPoint(59.331349, 18.06),
        destinationPoint: const GeoPoint(59.35, 18.08),
        lockFromQuoteId: lockFrom,
      );

  test('a pin move sends lockFromQuoteId; other asks do not', () async {
    final quotes = repository();
    await ask(quotes);
    expect(bodies.single.containsKey('lockFromQuoteId'), isFalse);
    quotes.forgetAnswers();
    await ask(quotes, lockFrom: 'q_root');
    expect(bodies.last['lockFromQuoteId'], 'q_root');
  });

  test('a quote asked with a lock is not reused for one without', () async {
    final quotes = repository();
    await ask(quotes, lockFrom: 'q_root');
    await ask(quotes);
    expect(bodies, hasLength(2));
  });

  for (final result in PriceLockResult.values) {
    test('priceLock ${result.name} is read', () async {
      priceLock = {
        'rootQuoteId': 'q_root',
        'meters': 150,
        'maxMeters': 300,
        'result': result.name,
      };
      final quote = await ask(repository(), lockFrom: 'q_root');
      final lock = quote.priceLock!;
      expect(lock.rootQuoteId, 'q_root');
      expect(lock.meters, 150);
      expect(lock.maxMeters, 300);
      expect(lock.result, result);
    });
  }

  test('no priceLock (an older server, or outside the circle): null', () async {
    final quote = await ask(repository(), lockFrom: 'q_root');
    expect(quote.priceLock, isNull);
  });

  test('an unknown result or a broken priceLock is ignored', () async {
    for (final raw in [
      {'rootQuoteId': 'q', 'meters': 1, 'maxMeters': 300, 'result': 'frozen'},
      {'meters': 1, 'maxMeters': 300, 'result': 'kept'},
      'kept',
    ]) {
      expect(PriceLock.fromWire(raw), isNull, reason: '$raw');
    }
  });
}
