import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/cleaning_fee/data/api_cleaning_fee_repository.dart';
import 'package:movera_rider/features/cleaning_fee/domain/cleaning_fee_repository.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

/// Contract 0.18.259 (frozen 5e7fd96a), the rider's cleaning claims:
/// (1) a photo url is an origin-relative path starting /api/v1/ (as
/// TripProjection.driver.photoUrl), read with the rider's sign-in;
/// (5) Pay's 402 payment_action_required is the booking's shape (details
/// ["paymentIntentId:pi_..."]): the app runs the bank check (the secret
/// from GET /rider/cards/intents/{id}), then POSTs .../pay again with a NEW
/// Idempotency-Key; the server reuses its waiting intent.
class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.result);
  final CardActionResult result;
  final asked = <String>[];
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    asked.add(paymentIntentId);
    return result;
  }
}

void main() {
  // An origin with a path of its own: the photo path must go to the ORIGIN
  // joined as the app joins every /api/v1 path, never doubled.
  const env = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  const bankCheck = {
    'code': 'conflict',
    'message': 'Your bank asks you to confirm this payment.',
    'reason': 'payment_action_required',
    'details': ['paymentIntentId:pi_7'],
  };
  const claimJson = {
    'claimId': 'cl_1',
    'tripId': 't1',
    'state': 'approved',
    'amountAsked': {'amountMinor': 60000, 'currency': 'SEK'},
    'words': '',
    'photos': [
      {'photoId': 'p1', 'url': '/api/v1/rider/cleaning-claims/cl_1/photos/p1'},
    ],
    'askedAt': '2026-12-23T14:00:00Z',
  };

  late List<http.Request> seen;
  ApiCleaningFeeRepository repo(
    List<(int, Object)> payAnswers, {
    CardActionConfirmer? confirmer,
  }) {
    seen = [];
    var next = 0;
    return ApiCleaningFeeRepository(
      api: ApiClient(
        env: env,
        client: MockClient((request) async {
          seen.add(request);
          final path = request.url.path;
          if (path.endsWith('/photos/p1')) {
            return http.Response.bytes([1, 2, 3], 200);
          }
          final (code, body) = path.endsWith('/pay')
              ? payAnswers[next++]
              : path.endsWith('/disagree')
              ? (200, claimJson)
              : (
                  200,
                  {
                    'items': [claimJson],
                  },
                );
          return http.Response(
            jsonEncode(body),
            code,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
      confirmer: confirmer ?? _Confirmer(const CardActionSucceeded()),
    );
  }

  test('the claims list', () async {
    final r = repo([]);
    final claims = await r.claims();
    expect(seen.single.method, 'GET');
    expect(seen.single.url.path, '/api/v1/rider/cleaning-claims');
    expect(claims.single.claimId, 'cl_1');
  });

  test('the list follows nextCursor to the last page', () async {
    final asked = <Uri>[];
    final r = ApiCleaningFeeRepository(
      api: ApiClient(
        env: env,
        client: MockClient((request) async {
          asked.add(request.url);
          final cursor = request.url.queryParameters['cursor'];
          final body = cursor == null
              ? {
                  'items': [claimJson],
                  'nextCursor': 'c2',
                }
              : {
                  'items': [
                    {...claimJson, 'claimId': 'cl_2'},
                  ],
                };
          return http.Response(
            jsonEncode(body),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    final claims = await r.claims();
    expect(claims.map((c) => c.claimId), ['cl_1', 'cl_2']);
    expect(asked, hasLength(2));
    expect(asked[1].queryParameters['cursor'], 'c2');
  });

  test('(1) a photo path is read at the server origin', () async {
    final r = repo([]);
    final bytes = await r.photoBytes(
      '/api/v1/rider/cleaning-claims/cl_1/photos/p1',
    );
    expect(bytes, [1, 2, 3]);
    expect(
      seen.single.url.toString(),
      'https://api.example.test/api/v1/rider/cleaning-claims/cl_1/photos/p1',
    );
  });

  test('(1) a url that is not our /api/v1 path is never asked (the '
      'sign-in stays home)', () async {
    final r = repo([]);
    expect(await r.photoBytes('https://elsewhere.test/a.jpg'), isNull);
    expect(await r.photoBytes('/other/a.jpg'), isNull);
    expect(seen, isEmpty);
  });

  test('a lost answer: noAnswer, and the next Pay sends the SAME key; '
      'after a real answer a new one', () async {
    seen = [];
    var n = 0;
    final r = ApiCleaningFeeRepository(
      api: ApiClient(
        env: env,
        client: MockClient((request) async {
          seen.add(request);
          if (n++ == 0) throw http.ClientException('connection lost');
          return http.Response(
            jsonEncode(claimJson),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
      confirmer: _Confirmer(const CardActionSucceeded()),
    );
    expect(await r.pay('cl_1'), CleaningFeePayResult.noAnswer);
    expect(await r.pay('cl_1'), CleaningFeePayResult.paid);
    expect(await r.pay('cl_1'), CleaningFeePayResult.paid);
    final keys = [for (final q in seen) q.headers['Idempotency-Key']];
    expect(keys[0], isNotNull);
    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
  });

  test('(5) the bank check, then .../pay again with a NEW key: paid', () async {
    final confirmer = _Confirmer(const CardActionSucceeded());
    final r = repo([(402, bankCheck), (200, claimJson)], confirmer: confirmer);
    expect(await r.pay('cl_1'), CleaningFeePayResult.paid);
    expect(confirmer.asked, ['pi_7']);
    final pays = [
      for (final q in seen)
        if (q.url.path == '/api/v1/rider/cleaning-claims/cl_1/pay') q,
    ];
    expect(pays, hasLength(2));
    expect(pays[0].headers['Idempotency-Key'], isNotNull);
    expect(
      pays[1].headers['Idempotency-Key'],
      isNot(pays[0].headers['Idempotency-Key']),
    );
  });

  test(
    '(5) the rider closes the check: one pay sent, bank-check words',
    () async {
      final confirmer = _Confirmer(const CardActionCancelledByRider());
      final r = repo([(402, bankCheck)], confirmer: confirmer);
      expect(await r.pay('cl_1'), CleaningFeePayResult.actionRequired);
      expect(seen.where((q) => q.url.path.endsWith('/pay')), hasLength(1));
    },
  );

  test('(5) declined after the check', () async {
    final r = repo([
      (402, bankCheck),
      (402, {'code': 'conflict', 'message': 'x', 'reason': 'payment_declined'}),
    ]);
    expect(await r.pay('cl_1'), CleaningFeePayResult.declined);
  });

  for (final reason in [
    'cleaning_charging_off',
    'cleaning_no_card',
    'cleaning_claim_settled',
  ]) {
    test('409 $reason', () async {
      final r = repo([
        (409, {'code': 'conflict', 'message': 'x', 'reason': reason}),
      ]);
      expect(await r.pay('cl_1'), CleaningFeePayResult.ofRefusal(409, reason));
    });
  }

  test("I don't agree: POST .../disagree, no words", () async {
    final r = repo([]);
    expect(await r.disagree('cl_1'), isTrue);
    expect(seen.single.url.path, '/api/v1/rider/cleaning-claims/cl_1/disagree');
    expect(jsonDecode(seen.single.body.isEmpty ? '{}' : seen.single.body), {});
  });
}
