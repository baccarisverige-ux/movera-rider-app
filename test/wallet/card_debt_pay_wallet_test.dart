import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/wallet/application/card_debt_method_choice.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/application/card_debt_wallet_pm.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';

/// Wave 2 D-8 (contract 0.18.229 debtWallet.payNow "saved card or Apple Pay /
/// Google Pay"): Pay now with the wallet asks the shared sheet (W1) for a pm,
/// label "Movera" and the debt amount (owner Q1=A), then the same POST once;
/// the same Idempotency-Key on a network retry; 402 action -> bank check ->
/// second call with paymentIntentId; 429 too many tries; cancel = no call.
final _debt = CardDebt(
  tripId: 'trp_1',
  amount: const Money(17900, 'SEK'),
  status: CardDebtStatus.open,
  createdAt: DateTime.utc(2026, 12, 10, 8),
);

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

final _paid = {
  'tripId': 'trp_1',
  'amount': {'amountMinor': 17900, 'currency': 'SEK'},
  'status': 'paid',
  'createdAt': '2026-12-10T08:00:00Z',
};

Map<String, Object?> _err(String reason, {List<String>? details}) => {
  'code': reason,
  'message': reason,
  'requestId': 'r1',
  'retryable': false,
  'reason': reason,
  'details': ?details,
};

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.result);
  final CardActionResult result;
  final asked = <String>[];
  @override
  Future<CardActionResult> confirm(String id) async {
    asked.add(id);
    return result;
  }
}

void main() {
  late List<http.Request> calls;

  CardDebtPayer payer(
    Future<http.Response> Function(int n, http.Request r) answer, {
    CardActionConfirmer? confirmer,
  }) => CardDebtPayer(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((r) {
        calls.add(r);
        return answer(calls.length, r);
      }),
    ),
    confirmer: confirmer ?? _Confirmer(const CardActionSucceeded()),
  );

  setUp(() => calls = []);

  const wallet = CardDebtWallet('apple_pay');

  test(
    'wallet pm from the sheet (label Movera, debt amount), one POST',
    () async {
      final sheet = FakePlatformPaySheet(
        result: const PlatformPaySucceeded('pm_wallet_1'),
      );
      final out = await payCardDebtWith(
        payer((_, _) async => _json(200, _paid)),
        _debt,
        wallet,
        walletPm: walletPmFrom(sheet),
      );
      expect(out, isA<CardDebtPayPaid>());
      expect(sheet.calls.single.label, 'Movera');
      expect(sheet.calls.single.amount, const Money(17900, 'SEK'));
      expect(sheet.calls.single.currency, 'SEK');
      expect(calls, hasLength(1));
      expect(jsonDecode(calls.single.body), {'paymentMethodId': 'pm_wallet_1'});
    },
  );

  test('network error: sent again once with the SAME key', () async {
    final out = await payCardDebtWith(
      payer((n, _) async {
        if (n == 1) throw http.ClientException('offline');
        return _json(200, _paid);
      }),
      _debt,
      wallet,
      walletPm: walletPmFrom(FakePlatformPaySheet()),
    );
    expect(out, isA<CardDebtPayPaid>());
    expect(calls, hasLength(2));
    expect(
      calls[0].headers['Idempotency-Key'] ??
          calls[0].headers['idempotency-key'],
      isNotNull,
    );
    expect(
      calls[1].headers['Idempotency-Key'] ??
          calls[1].headers['idempotency-key'],
      calls[0].headers['Idempotency-Key'] ??
          calls[0].headers['idempotency-key'],
    );
  });

  test('402 action: bank check, then again with paymentIntentId', () async {
    final confirmer = _Confirmer(const CardActionSucceeded());
    final out = await payCardDebtWith(
      payer(
        (n, _) async => n == 1
            ? _json(
                402,
                _err(
                  'payment_action_required',
                  details: ['paymentIntentId:pi_9'],
                ),
              )
            : _json(200, _paid),
        confirmer: confirmer,
      ),
      _debt,
      wallet,
      walletPm: walletPmFrom(FakePlatformPaySheet()),
    );
    expect(out, isA<CardDebtPayPaid>());
    expect(confirmer.asked, ['pi_9']);
    expect(jsonDecode(calls[1].body), {
      'paymentMethodId': 'pm_fake_wallet',
      'paymentIntentId': 'pi_9',
    });
  });

  test('429: too many tries', () async {
    final out = await payCardDebtWith(
      payer((_, _) async => _json(429, _err('card_debt_too_many_tries'))),
      _debt,
      wallet,
      walletPm: walletPmFrom(FakePlatformPaySheet()),
    );
    expect((out as CardDebtPayRefused).why, CardDebtPayRefusal.tooManyTries);
  });

  test('sheet cancelled: no call', () async {
    final out = await payCardDebtWith(
      payer((_, _) async => _json(200, _paid)),
      _debt,
      wallet,
      walletPm: walletPmFrom(
        FakePlatformPaySheet(result: const PlatformPayCancelled()),
      ),
    );
    expect(out, isA<CardDebtPayCancelled>());
    expect(calls, isEmpty);
  });

  test('sheet unavailable or failed: refused, no call', () async {
    for (final sheet in [
      FakePlatformPaySheet.web(),
      FakePlatformPaySheet(result: const PlatformPayFailed()),
    ]) {
      final out = await payCardDebtWith(
        payer((_, _) async => _json(200, _paid)),
        _debt,
        wallet,
        walletPm: walletPmFrom(sheet),
      );
      expect(out, isA<CardDebtPayRefused>());
    }
    expect(calls, isEmpty);
  });
}
