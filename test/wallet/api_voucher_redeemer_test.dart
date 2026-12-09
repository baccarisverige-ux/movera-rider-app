import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/wallet/data/api_voucher_redeemer.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';

/// Promotions server route (supervisor 2026-12-09):
/// POST /api/v1/rider/vouchers/redeem {code} with an Idempotency-Key.
void main() {
  late List<http.Request> sent;

  ApiVoucherRedeemer redeemer(int status, Map<String, dynamic> body) {
    sent = [];
    return ApiVoucherRedeemer(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          sent.add(request);
          return http.Response(jsonEncode(body), status);
        }),
      ),
    );
  }

  Map<String, dynamic> ok({bool already = false}) => {
    'voucherId': 'vch_1',
    'code': 'MOVERA50',
    'credited': {'amountMinor': 5000, 'currency': 'SEK'},
    'balance': {'amountMinor': 6500, 'currency': 'SEK'},
    'redeemedAt': '2026-12-09T20:00:00Z',
    'alreadyRedeemed': already,
  };

  test(
    '200: credited and the new balance; code trimmed and upper case',
    () async {
      final r = redeemer(200, ok());
      final outcome = await r.redeem('  movera50 ', currency: 'SEK');
      expect(outcome, isA<VoucherCredited>());
      final credited = outcome as VoucherCredited;
      expect(credited.amount, const Money(5000, 'SEK'));
      expect(credited.balance, const Money(6500, 'SEK'));
      expect(credited.alreadyRedeemed, isFalse);

      final request = sent.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/rider/vouchers/redeem');
      expect(jsonDecode(request.body), {'code': 'MOVERA50'});
      expect(request.headers['Idempotency-Key'], isNotEmpty);
    },
  );

  test('200 alreadyRedeemed is passed on', () async {
    final outcome =
        await redeemer(
              200,
              ok(already: true),
            ).redeem('MOVERA50', currency: 'SEK')
            as VoucherCredited;
    expect(outcome.alreadyRedeemed, isTrue);
  });

  test('the same code retried reuses its Idempotency-Key', () async {
    final r = redeemer(200, ok());
    await r.redeem('MOVERA50', currency: 'SEK');
    final first = sent.single.headers['Idempotency-Key'];
    await r.redeem('movera50', currency: 'SEK');
    expect(sent.last.headers['Idempotency-Key'], first);
  });

  test('a code of the wrong shape is invalid without a request', () async {
    final r = redeemer(200, ok());
    expect(await r.redeem('ab', currency: 'SEK'), isA<VoucherInvalid>());
    expect(await r.redeem('BAD CODE!', currency: 'SEK'), isA<VoucherInvalid>());
    expect(sent, isEmpty);
  });

  test('400 voucher_invalid', () async {
    final r = redeemer(400, {
      'code': 'invalid_request',
      'reason': 'voucher_invalid',
      'message': 'x',
    });
    expect(await r.redeem('NOPE1', currency: 'SEK'), isA<VoucherInvalid>());
  });

  test('409 voucher_used', () async {
    final r = redeemer(409, {'code': 'conflict', 'reason': 'voucher_used'});
    expect(await r.redeem('USED1', currency: 'SEK'), isA<VoucherUsed>());
  });

  test('409 voucher_expired', () async {
    final r = redeemer(409, {'code': 'conflict', 'reason': 'voucher_expired'});
    expect(await r.redeem('OLD2025', currency: 'SEK'), isA<VoucherExpired>());
  });

  test('a server error is a failure, not a credit', () async {
    final r = redeemer(500, {'code': 'internal'});
    expect(await r.redeem('MOVERA50', currency: 'SEK'), isA<VoucherFailed>());
  });
}
