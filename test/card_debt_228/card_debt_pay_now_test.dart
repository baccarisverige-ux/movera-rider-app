import 'dart:io';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// P3 step 8 point 4 (contract v0.18.228 debtWallet.payNow, openapi POST
/// /rider/card-debts/{tripId}/pay and GET /rider/cards/intents/{id}): Pay now
/// sends one Idempotency-Key per tap (the same on a network retry); 402
/// payment_action_required finishes the bank check with the generic
/// CardActionConfirmer, then calls again with paymentIntentId; every refusal
/// reads in the contract's words.
ApiClient _api(Future<http.Response> Function(http.Request r) handler) =>
    ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(handler),
    );

http.Response _json(int status, Object body) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

http.Response _error(
  int status,
  String code,
  String reason, {
  List<String>? details,
}) => _json(status, {
  'code': code,
  'message': reason,
  'requestId': 'r1',
  'retryable': false,
  'reason': reason,
  'details': ?details,
});

final _paid = {
  'tripId': 'trp_1',
  'amount': {'amountMinor': 18000, 'currency': 'SEK'},
  'status': 'paid',
  'createdAt': '2026-12-10T08:00:00Z',
  'nextRetryAt': null,
};

final _debt = CardDebt(
  tripId: 'trp_1',
  amount: const Money(18000, 'SEK'),
  status: CardDebtStatus.nextPayment,
  createdAt: DateTime.utc(2026, 12, 10, 8),
);

class _FakeConfirmer implements CardActionConfirmer {
  _FakeConfirmer(this.result);
  final CardActionResult result;
  final asked = <String>[];
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    asked.add(paymentIntentId);
    return result;
  }
}

// Read once at the top (not inside a test case): the contract copy is data.
Map<String, dynamic> get _contract =>
    jsonDecode(File('contracts/contract.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  setUp(() => L10n.use('en'));

  group('CardDebtPayer', () {
    test(
      '200: one POST to the debt with the method and an Idempotency-Key',
      () async {
        final sent = <http.Request>[];
        final payer = CardDebtPayer(
          api: _api((r) async {
            sent.add(r);
            return _json(200, _paid);
          }),
          confirmer: _FakeConfirmer(const CardActionSucceeded()),
        );
        final out = await payer.pay(_debt, paymentMethodId: 'pm_1');
        expect(out, isA<CardDebtPayPaid>());
        expect(sent.single.method, 'POST');
        expect(sent.single.url.path, '/api/v1/rider/card-debts/trp_1/pay');
        expect(jsonDecode(sent.single.body), {'paymentMethodId': 'pm_1'});
        expect(
          sent.single.headers['Idempotency-Key'] ??
              sent.single.headers['idempotency-key'],
          isNotEmpty,
        );
      },
    );

    test(
      'a network error is retried once with the SAME key; a new tap uses a new key',
      () async {
        final keys = <String?>[];
        var calls = 0;
        final payer = CardDebtPayer(
          api: _api((r) async {
            keys.add(
              r.headers['Idempotency-Key'] ?? r.headers['idempotency-key'],
            );
            calls += 1;
            if (calls == 1) throw http.ClientException('offline');
            return _json(200, _paid);
          }),
          confirmer: _FakeConfirmer(const CardActionSucceeded()),
        );
        expect(
          await payer.pay(_debt, paymentMethodId: 'pm_1'),
          isA<CardDebtPayPaid>(),
        );
        expect(keys, hasLength(2));
        expect(keys[1], keys[0]);
        await payer.pay(_debt, paymentMethodId: 'pm_1');
        expect(keys[2], isNot(keys[0]));
      },
    );

    test(
      '402 payment_action_required: the bank check, then the second call with paymentIntentId',
      () async {
        final bodies = <Object?>[];
        final confirmer = _FakeConfirmer(const CardActionSucceeded());
        final payer = CardDebtPayer(
          api: _api((r) async {
            bodies.add(jsonDecode(r.body));
            if (bodies.length == 1) {
              return _error(
                402,
                'conflict',
                'payment_action_required',
                details: ['paymentIntentId:pi_9'],
              );
            }
            return _json(200, _paid);
          }),
          confirmer: confirmer,
        );
        expect(
          await payer.pay(_debt, paymentMethodId: 'pm_1'),
          isA<CardDebtPayPaid>(),
        );
        expect(confirmer.asked, ['pi_9']);
        expect(bodies, [
          {'paymentMethodId': 'pm_1'},
          {'paymentMethodId': 'pm_1', 'paymentIntentId': 'pi_9'},
        ]);
      },
    );

    test(
      'the bank check failed or not started: declined, no second call',
      () async {
        for (final result in const <CardActionResult>[
          CardActionFailed(declineCode: 'x'),
          CardActionCouldNotStart(),
        ]) {
          var calls = 0;
          final payer = CardDebtPayer(
            api: _api((r) async {
              calls += 1;
              return _error(
                402,
                'conflict',
                'payment_action_required',
                details: ['paymentIntentId:pi_9'],
              );
            }),
            confirmer: _FakeConfirmer(result),
          );
          final out = await payer.pay(_debt, paymentMethodId: 'pm_1');
          expect(out, isA<CardDebtPayRefused>(), reason: '$result');
          expect((out as CardDebtPayRefused).why, CardDebtPayRefusal.declined);
          expect(calls, 1);
        }
      },
    );

    test('the bank check cancelled by the rider: cancelled, no second call '
        '(Fable F2 fix 5: no declined sheet)', () async {
      var calls = 0;
      final payer = CardDebtPayer(
        api: _api((r) async {
          calls += 1;
          return _error(
            402,
            'conflict',
            'payment_action_required',
            details: ['paymentIntentId:pi_9'],
          );
        }),
        confirmer: _FakeConfirmer(const CardActionCancelledByRider()),
      );
      final out = await payer.pay(_debt, paymentMethodId: 'pm_1');
      expect(out, isA<CardDebtPayCancelled>());
      expect(calls, 1);
    });

    test('each refusal of the server maps to its reason', () async {
      final cases = <http.Response, CardDebtPayRefusal>{
        _error(402, 'conflict', 'payment_declined'):
            CardDebtPayRefusal.declined,
        _error(409, 'conflict', 'card_debt_card_stopped'):
            CardDebtPayRefusal.cardStopped,
        _error(409, 'conflict', 'card_debt_disputed'):
            CardDebtPayRefusal.disputed,
        _error(409, 'conflict', 'card_debt_not_open'):
            CardDebtPayRefusal.notOpen,
        _error(409, 'conflict', 'card_job_running'): CardDebtPayRefusal.busy,
        _error(429, 'rate_limited', 'card_debt_too_many_tries'):
            CardDebtPayRefusal.tooManyTries,
        _error(404, 'not_found', 'card_debt_not_found'):
            CardDebtPayRefusal.notFound,
        _error(500, 'internal', 'boom'): CardDebtPayRefusal.unknown,
      };
      for (final entry in cases.entries) {
        final payer = CardDebtPayer(
          api: _api((r) async => entry.key),
          confirmer: _FakeConfirmer(const CardActionSucceeded()),
        );
        final out = await payer.pay(_debt, paymentMethodId: 'pm_1');
        expect(
          (out as CardDebtPayRefused).why,
          entry.value,
          reason: entry.value.name,
        );
      }
    });
  });

  test('the texts are the contract\'s (debtWallet.texts.paid, errorTexts)', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final contract = _contract;
    final dw = contract['debtWallet'] as Map<String, dynamic>;
    final errors = dw['errorTexts'] as Map<String, dynamic>;
    String en(String k) => (errors[k] as Map)['en'] as String;
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.cardStopped, l10n),
      en('card_debt_card_stopped'),
    );
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.disputed, l10n),
      en('card_debt_disputed'),
    );
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.notOpen, l10n),
      en('card_debt_not_open'),
    );
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.notFound, l10n),
      en('card_debt_not_found'),
    );
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.tooManyTries, l10n),
      en('card_debt_too_many_tries'),
    );
    expect(
      cardDebtRefusalText(CardDebtPayRefusal.declined, l10n),
      l10n.topUpDeclined,
    );
    expect(cardDebtRefusalText(CardDebtPayRefusal.busy, l10n), l10n.errServer);
    final paid = cardDebtPaidText(_debt, l10n);
    expect(paid, startsWith('Thank you. '));
    expect(paid, contains('is paid. Your receipt is in your Activity.'));
  });
}
