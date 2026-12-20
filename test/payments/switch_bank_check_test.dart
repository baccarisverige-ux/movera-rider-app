// W2 switch Layer 2 (plan section 7): a 402 payment_action_required on the
// method switch runs the bank check (CardActionConfirmer.confirm(pi)), then
// sends the PATCH again with paymentMethodId = pi_. On every error the ride
// keeps its old method (no second PATCH, a PaymentSwitchException).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

http.Response _json(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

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
  late List<Map<String, dynamic>> bodies;

  ApiClient api({required int secondStatus}) {
    bodies = [];
    return ApiClient(
      env: _live,
      client: MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
        if (bodies.length == 1) {
          return _json({
            'code': 'payment_required',
            'reason': 'payment_action_required',
            'details': ['paymentIntentId:pi_9'],
          }, 402);
        }
        if (secondStatus != 200) {
          return _json({
            'code': 'payment_required',
            'reason': 'payment_declined',
          }, secondStatus);
        }
        return _json({
          'tripId': 'trp_1',
          'version': 6,
          'paymentMethod': 'card',
        }, 200);
      }),
    );
  }

  test(
    'succeeded: the PATCH is sent again with paymentMethodId = pi_',
    () async {
      final confirmer = _Confirmer(const CardActionSucceeded());
      final session = RideSession()..observeProjectionVersion('trp_1', 4);
      final c = PaymentSwitchController(
        api: api(secondStatus: 200),
        session: session,
        confirmer: confirmer,
      );
      final p = await c.switchMethod(
        tripId: 'trp_1',
        paymentMethod: 'card',
        paymentMethodId: 'pm_1',
      );
      expect(confirmer.asked, ['pi_9']);
      expect(bodies, hasLength(2));
      expect(bodies[0]['paymentMethodId'], 'pm_1');
      expect(bodies[1], {
        'expectedVersion': 4,
        'paymentMethod': 'card',
        'paymentMethodId': 'pi_9',
      });
      expect(p['paymentMethod'], 'card');
      expect(session.projectionVersionOf('trp_1'), 6);
    },
  );

  final errors = <(String, CardActionResult, PaymentSwitchFailure)>[
    (
      'failed',
      const CardActionFailed(declineCode: 'x'),
      PaymentSwitchFailure.declined,
    ),
    (
      'cancelled',
      const CardActionCancelledByRider(),
      PaymentSwitchFailure.cancelled,
    ),
    (
      'could not start',
      const CardActionCouldNotStart(),
      PaymentSwitchFailure.unknown,
    ),
  ];
  for (final (name, result, failure) in errors) {
    test('$name: no second PATCH, the old method stays ($failure)', () async {
      final confirmer = _Confirmer(result);
      final c = PaymentSwitchController(
        api: api(secondStatus: 200),
        confirmer: confirmer,
      );
      await expectLater(
        c.switchMethod(
          tripId: 'trp_1',
          paymentMethod: 'card',
          paymentMethodId: 'pm_1',
        ),
        throwsA(
          isA<PaymentSwitchException>().having(
            (e) => e.failure,
            'failure',
            failure,
          ),
        ),
      );
      expect(confirmer.asked, ['pi_9']);
      expect(bodies, hasLength(1));
    });
  }

  test('the second PATCH refused: its reason, no third PATCH', () async {
    final confirmer = _Confirmer(const CardActionSucceeded());
    final c = PaymentSwitchController(
      api: api(secondStatus: 402),
      confirmer: confirmer,
    );
    await expectLater(
      c.switchMethod(tripId: 'trp_1', paymentMethod: 'card'),
      throwsA(
        isA<PaymentSwitchException>().having(
          (e) => e.failure,
          'failure',
          PaymentSwitchFailure.declined,
        ),
      ),
    );
    expect(bodies, hasLength(2));
    expect(confirmer.asked, ['pi_9']);
  });

  test('without a confirmer: Layer 1 behaviour (bankCheck)', () async {
    final c = PaymentSwitchController(api: api(secondStatus: 200));
    await expectLater(
      c.switchMethod(tripId: 'trp_1', paymentMethod: 'card'),
      throwsA(
        isA<PaymentSwitchException>()
            .having((e) => e.failure, 'f', PaymentSwitchFailure.bankCheck)
            .having((e) => e.paymentIntentId, 'pi', 'pi_9'),
      ),
    );
    expect(bodies, hasLength(1));
  });
}
