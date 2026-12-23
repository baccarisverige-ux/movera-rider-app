import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/vouchers/application/voucher_controller.dart';
import 'package:movera_rider/features/vouchers/data/voucher_repository.dart';

/// Payment screens D-V (owner 2026-12-17; contract.json#promotions.vouchers):
/// the redeem flow, its texts' reasons, one request per code, no request for
/// an impossible code, alreadyRedeemed = voucher_used, the code never logged.
class FakeVouchers implements VoucherRepository {
  final calls = <(String, String)>[];
  Object? error;
  bool alreadyRedeemed = false;
  Completer<void>? gate;

  @override
  Future<VoucherRedeemed> redeem(
    String code, {
    required String idempotencyKey,
  }) async {
    calls.add((code, idempotencyKey));
    await gate?.future;
    final e = error;
    if (e != null) throw e;
    return VoucherRedeemed(
      credited: const Money(2500, 'SEK'),
      balance: const Money(7500, 'SEK'),
      alreadyRedeemed: alreadyRedeemed,
    );
  }
}

ApiError _api(int? status, {String code = 'x', String? reason}) =>
    ApiError(code: code, message: 'm', statusCode: status, reason: reason);

void main() {
  late FakeVouchers repo;
  late int credited;
  VoucherController make() => VoucherController(
    repository: repo,
    sheetId: 's1',
    onCredited: () async => credited++,
  );
  setUp(() {
    repo = FakeVouchers();
    credited = 0;
  });

  test(
    'a valid code: one POST (trimmed, upper case), added, the credit refresh runs',
    () async {
      final c = make()..codeChanged(' gift-50 ');
      expect(c.canSubmit, isTrue);
      expect(await c.submit(), isTrue);
      expect(repo.calls, [('GIFT-50', 'voucher:s1:1')]);
      expect(c.stage, VoucherStage.added);
      expect(c.credited, const Money(2500, 'SEK'));
      expect(credited, 1);
      expect(c.canSubmit, isFalse, reason: 'one code per sheet');
    },
  );

  test(
    'alreadyRedeemed: nothing credited now → voucher_used, no refresh',
    () async {
      repo.alreadyRedeemed = true;
      final c = make()..codeChanged('GIFT-50');
      expect(await c.submit(), isFalse);
      expect(c.stage, VoucherStage.refused);
      expect(c.reason, 'voucher_used');
      expect(credited, 0);
    },
  );

  for (final (name, error, reason) in [
    (
      '400 voucher_invalid',
      _api(400, code: 'invalid_request', reason: 'voucher_invalid'),
      'voucher_invalid',
    ),
    (
      '409 voucher_expired',
      _api(409, code: 'conflict', reason: 'voucher_expired'),
      'voucher_expired',
    ),
    (
      '409 voucher_used',
      _api(409, code: 'conflict', reason: 'voucher_used'),
      'voucher_used',
    ),
    ('another 400', _api(400, code: 'invalid_request'), 'voucher_invalid'),
    ('no connection', _api(null, code: 'NETWORK'), 'network'),
    ('500', _api(500, code: 'internal'), 'network'),
    ('429', _api(429, code: 'rate_limited'), 'too_many'),
  ]) {
    test('$name → $reason; editing the code clears it', () async {
      repo.error = error;
      final c = make()..codeChanged('GIFT-50');
      expect(await c.submit(), isFalse);
      expect(c.reason, reason);
      expect(credited, 0);
      c.codeChanged('GIFT-51');
      expect(c.reason, isNull);
      expect(c.canSubmit, isTrue);
    });
  }

  test(
    'fix B: the Idempotency-Key never holds the code; a changed code gets a new key; a retry after network reuses its key',
    () async {
      repo.error = _api(null, code: 'NETWORK');
      final c = make()..codeChanged('GIFT-50');
      await c.submit();
      await c.submit(); // retry after "network"
      c.codeChanged('OTHER-77');
      await c.submit();
      c.codeChanged('gift-50'); // the first code typed again
      await c.submit();
      final keys = [for (final call in repo.calls) call.$2];
      expect(keys, [
        'voucher:s1:1',
        'voucher:s1:1',
        'voucher:s1:2',
        'voucher:s1:1',
      ]);
      for (final k in keys) {
        expect(k, isNot(contains('GIFT')));
        expect(k, isNot(contains('OTHER')));
      }
    },
  );

  test('double tap: one POST', () async {
    repo.gate = Completer();
    final c = make()..codeChanged('GIFT-50');
    final a = c.submit();
    final b = c.submit();
    expect(c.canSubmit, isFalse);
    repo.gate!.complete();
    await Future.wait([a, b]);
    expect(repo.calls, hasLength(1));
  });

  for (final code in [
    '',
    'ab',
    'abc',
    'GIFT 50',
    'ÅÄÖ1',
    'A' * 25,
    'GIFT_50',
  ]) {
    test('impossible code "$code": Add off, no request', () async {
      final c = make()..codeChanged(code);
      expect(c.canSubmit, isFalse);
      expect(await c.submit(), isFalse);
      expect(repo.calls, isEmpty);
    });
  }

  test('the code is never in a log line', () async {
    final lines = <String>[];
    final original = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
    try {
      repo.error = _api(
        400,
        code: 'invalid_request',
        reason: 'voucher_invalid',
      );
      final c = make()..codeChanged('SECRET-CODE-1');
      await c.submit();
    } finally {
      debugPrint = original;
    }
    expect(lines, isNotEmpty);
    expect(lines.where((l) => l.contains('SECRET-CODE-1')), isEmpty);
  });

  test(
    'HTTP: POST /rider/vouchers/redeem { code } with the Idempotency-Key; the answer read',
    () async {
      final seen = <http.Request>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          seen.add(request);
          return http.Response(
            jsonEncode({
              'voucherId': 'vch_1',
              'code': 'GIFT-50',
              'credited': {'amountMinor': 2500, 'currency': 'SEK'},
              'balance': {'amountMinor': 7500, 'currency': 'SEK'},
              'redeemedAt': '2026-12-17T12:00:00Z',
              'alreadyRedeemed': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final answer = await ApiVoucherRepository(
        api: api,
      ).redeem('GIFT-50', idempotencyKey: 'voucher:s1:1');
      expect(seen.single.method, 'POST');
      expect(seen.single.url.path, '/api/v1/rider/vouchers/redeem');
      expect(jsonDecode(seen.single.body), {'code': 'GIFT-50'});
      expect(seen.single.headers['Idempotency-Key'], 'voucher:s1:1');
      expect(answer.credited, const Money(2500, 'SEK'));
      expect(answer.alreadyRedeemed, isFalse);
    },
  );

  test(
    'RiderAppConfig.vouchersEnabled: true only when the server says true',
    () {
      Map<String, Object?> doc(Object? v) => {
        'version': 2,
        'publishedAt': '2026-12-17T00:00:00Z',
        'zoneId': 'Z001',
        'currency': 'SEK',
        'timeZone': 'Europe/Stockholm',
        'vouchersEnabled': ?v,
      };
      expect(RiderAppConfig.fromJson(doc(true))!.vouchersEnabled, isTrue);
      for (final v in [false, null, 'true', 1]) {
        expect(
          RiderAppConfig.fromJson(doc(v))?.vouchersEnabled ?? false,
          isFalse,
          reason: '$v',
        );
      }
    },
  );
}
