// W2 switch Layer 2 S2: switching a booked ride to Apple Pay / Google Pay
// opens the shared wallet sheet (W1 PlatformPaySheet) with the contract
// walletSheet.label and the ride's current price, then PATCHes with the
// pm_ it gave. Cancelled / unavailable / failed: no PATCH, old method kept.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

void main() {
  tearDown(() => L10n.use('en'));
  late List<Map<String, dynamic>> bodies;

  ApiClient api() {
    bodies = [];
    return ApiClient(
      env: _live,
      client: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({'tripId': 'trp_1', 'version': 2, 'paymentMethod': 'x'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  }

  test('the label is the contract walletSheet.label in en / sv / fr', () {
    expect(walletSheetLabel('en'), 'Movera ride (estimate)');
    expect(walletSheetLabel('sv'), 'Movera-resa (uppskattat pris)');
    expect(walletSheetLabel('fr'), 'Course Movera (estimation)');
    expect(walletSheetLabel('de'), 'Movera ride (estimate)');
  });

  for (final (brand, method) in [
    ('apple', 'apple_pay'),
    ('google_pay', 'google_pay'),
  ]) {
    test(
      '$brand: the sheet gets label + current price, the PATCH its pm',
      () async {
        L10n.use('sv');
        final sheet = FakePlatformPaySheet(
          result: const PlatformPaySucceeded('pm_wallet_1'),
        );
        final c = PaymentSwitchController(api: api(), walletSheet: sheet);
        await c.switchTo(
          tripId: 'trp_1',
          brand: brand,
          price: const Money(17900, 'SEK'),
        );
        final call = sheet.calls.single;
        expect(call.label, 'Movera-resa (uppskattat pris)');
        expect(call.amount, const Money(17900, 'SEK'));
        expect(call.currency, 'SEK');
        expect(bodies.single, {
          'paymentMethod': method,
          'paymentMethodId': 'pm_wallet_1',
        });
      },
    );
  }

  final refusals = <(String, PlatformPayResult, PaymentSwitchFailure)>[
    ('cancelled', const PlatformPayCancelled(), PaymentSwitchFailure.cancelled),
    (
      'unavailable',
      const PlatformPayUnavailable(),
      PaymentSwitchFailure.notAvailable,
    ),
    ('failed', const PlatformPayFailed(), PaymentSwitchFailure.unknown),
  ];
  for (final (name, result, failure) in refusals) {
    test('wallet $name: no PATCH, old method kept', () async {
      final c = PaymentSwitchController(
        api: api(),
        walletSheet: FakePlatformPaySheet(result: result),
      );
      await expectLater(
        c.switchTo(
          tripId: 'trp_1',
          brand: 'apple',
          price: const Money(17900, 'SEK'),
        ),
        throwsA(
          isA<PaymentSwitchException>().having((e) => e.failure, 'f', failure),
        ),
      );
      expect(bodies, isEmpty);
    });
  }

  test('no sheet or no price: not available, no PATCH', () async {
    final c = PaymentSwitchController(api: api());
    await expectLater(
      c.switchTo(tripId: 'trp_1', brand: 'apple', price: null),
      throwsA(isA<PaymentSwitchException>()),
    );
    expect(bodies, isEmpty);
  });

  test('cash and card brands go straight to the PATCH', () async {
    final c = PaymentSwitchController(api: api());
    await c.switchTo(tripId: 'trp_1', brand: 'card:pm_7');
    await c.switchTo(tripId: 'trp_1', brand: 'cash');
    expect(bodies, [
      {'paymentMethod': 'card', 'paymentMethodId': 'pm_7'},
      {'paymentMethod': 'cash'},
    ]);
  });
}
