// Mock-up (a) Layer 1: PaymentSwitchController sends PATCH /trips/{id}
// with {expectedVersion, paymentMethod, paymentMethodId?} alone, maps every
// server answer, keeps the old method on every error, sends one request on
// a double tap. The stand-in server (InProcessMockClient) answers the same.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

http.Response _json(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  tearDown(() => L10n.use('en'));

  test('the body is exactly {expectedVersion, paymentMethod, '
      'paymentMethodId?}', () async {
    final requests = <http.Request>[];
    final session = RideSession()..observeProjectionVersion('trp_1', 4);
    final api = ApiClient(
      env: _live,
      client: MockClient((request) async {
        requests.add(request);
        return _json({
          'tripId': 'trp_1',
          'version': 5,
          'paymentMethod': 'card',
        }, 200);
      }),
    );
    final controller = PaymentSwitchController(api: api, session: session);
    final projection = await controller.switchMethod(
      tripId: 'trp_1',
      paymentMethod: 'card',
      paymentMethodId: 'pm_1',
    );
    final sent = requests.single;
    expect(sent.method, 'PATCH');
    expect(sent.url.path, '/api/v1/trips/trp_1');
    expect(jsonDecode(sent.body), {
      'expectedVersion': 4,
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_1',
    });
    expect(projection['paymentMethod'], 'card');
    expect(session.projectionVersionOf('trp_1'), 5);

    expect(PaymentSwitchController.bodyFor(paymentMethod: 'cash'), {
      'paymentMethod': 'cash',
    });
  });

  final answers = <(String, int, Map<String, Object?>, PaymentSwitchFailure)>[
    (
      'locked',
      400,
      {'code': 'invalid_request', 'reason': 'payment_method_locked'},
      PaymentSwitchFailure.locked,
    ),
    (
      'not available',
      400,
      {'code': 'invalid_request', 'reason': 'payment_method_not_available'},
      PaymentSwitchFailure.notAvailable,
    ),
    (
      'off',
      400,
      {'code': 'invalid_request', 'reason': 'payment_method_off'},
      PaymentSwitchFailure.off,
    ),
    (
      'card not found',
      400,
      {'code': 'invalid_request', 'reason': 'card_not_found'},
      PaymentSwitchFailure.notAvailable,
    ),
    (
      'declined',
      402,
      {'code': 'conflict', 'reason': 'payment_declined'},
      PaymentSwitchFailure.declined,
    ),
    (
      'bank check',
      402,
      {
        'code': 'conflict',
        'reason': 'payment_action_required',
        'details': ['paymentIntentId:pi_9'],
      },
      PaymentSwitchFailure.bankCheck,
    ),
    (
      'limit',
      409,
      {'code': 'conflict', 'reason': 'payment_switch_limit'},
      PaymentSwitchFailure.limit,
    ),
    (
      'ended',
      409,
      {'code': 'invalid_transition', 'reason': 'trip_ended'},
      PaymentSwitchFailure.ended,
    ),
    (
      'stale',
      409,
      {
        'code': 'version_mismatch',
        'projection': {
          'tripId': 'trp_1',
          'version': 7,
          'paymentMethod': 'cash',
        },
      },
      PaymentSwitchFailure.stale,
    ),
  ];
  for (final (name, status, body, failure) in answers) {
    test('$name: $status maps to $failure; the old method stays', () async {
      final session = RideSession()..observeProjectionVersion('trp_1', 4);
      final api = ApiClient(
        env: _live,
        client: MockClient(
          (_) async => _json({'message': name, ...body}, status),
        ),
      );
      final controller = PaymentSwitchController(api: api, session: session);
      var method = 'cash';
      try {
        final p = await controller.switchMethod(
          tripId: 'trp_1',
          paymentMethod: 'card',
        );
        method = p['paymentMethod'] as String;
        fail('no error');
      } on PaymentSwitchException catch (e) {
        expect(e.failure, failure);
        if (failure == PaymentSwitchFailure.bankCheck) {
          expect(e.paymentIntentId, 'pi_9');
        }
        expect(e.message(L10n.current), isNotEmpty);
      }
      expect(method, 'cash');
    });
  }

  test('bank check: the colon form (server) and the = form give the intent; '
      'an unknown reason (500) is "try again", not network', () {
    for (final line in ['paymentIntentId:pi_7', 'paymentIntentId=pi_7']) {
      final e = PaymentSwitchController.translate(
        ApiError(
          code: 'conflict',
          message: 'x',
          statusCode: 402,
          reason: 'payment_action_required',
          details: [line],
        ),
      );
      expect(e.failure, PaymentSwitchFailure.bankCheck);
      expect(e.paymentIntentId, 'pi_7');
    }
    final unknown = PaymentSwitchController.translate(
      const ApiError(code: 'internal', message: 'x', statusCode: 500),
    );
    expect(unknown.failure, PaymentSwitchFailure.unknown);
    expect(unknown.message(L10n.current), 'Try again');
  });

  test('network: no answer maps to network', () async {
    final api = ApiClient(
      env: _live,
      client: MockClient((_) async => throw const SocketLikeError()),
    );
    final controller = PaymentSwitchController(api: api);
    await expectLater(
      controller.switchMethod(tripId: 'trp_1', paymentMethod: 'card'),
      throwsA(
        isA<PaymentSwitchException>().having(
          (e) => e.failure,
          'failure',
          PaymentSwitchFailure.network,
        ),
      ),
    );
  });

  test('a double tap sends one request', () async {
    var calls = 0;
    final gate = Completer<void>();
    final api = ApiClient(
      env: _live,
      client: MockClient((_) async {
        calls++;
        await gate.future;
        return _json({'tripId': 'trp_1', 'paymentMethod': 'card'}, 200);
      }),
    );
    final controller = PaymentSwitchController(api: api);
    final a = controller.switchMethod(tripId: 'trp_1', paymentMethod: 'card');
    final b = controller.switchMethod(tripId: 'trp_1', paymentMethod: 'card');
    gate.complete();
    await Future.wait([a, b]);
    expect(calls, 1);
  });

  test('the contract texts in en / sv / fr', () {
    const e = PaymentSwitchException(PaymentSwitchFailure.limit);
    L10n.use('sv');
    expect(
      e.message(L10n.current),
      'Betalsättet för den här resan kan inte ändras fler gånger.',
    );
    L10n.use('fr');
    expect(
      const PaymentSwitchException(
        PaymentSwitchFailure.locked,
      ).message(L10n.current),
      // 0.18.253 (4): the words name every method paid in the app.
      "Une course payée dans l'application est toujours payée de cette "
      'façon.',
    );
  });

  group('stand-in server', () {
    late InProcessMockClient mock;
    late PaymentSwitchController controller;
    Map<String, dynamic> ride(String method) => {
      'id': 'r1',
      'tripId': 'r1',
      'status': 'driver_to_pickup',
      'version': 3,
      'paymentMethod': method,
    };
    setUp(() {
      mock = InProcessMockClient();
      controller = PaymentSwitchController(api: ApiClient(client: mock));
    });

    test('cash -> card switches and raises the version', () async {
      mock.rides['r1'] = ride('cash');
      await controller.switchMethod(
        tripId: 'r1',
        paymentMethod: 'card',
        paymentMethodId: 'card_1',
      );
      expect(mock.rides['r1']!['paymentMethod'], 'card');
      expect(mock.rides['r1']!['version'], 4);
    });

    Future<PaymentSwitchFailure> refused(String method, {String? id}) async {
      try {
        await controller.switchMethod(
          tripId: 'r1',
          paymentMethod: method,
          paymentMethodId: id,
        );
      } on PaymentSwitchException catch (e) {
        return e.failure;
      }
      fail('no error');
    }

    test(
      'card -> cash is locked; declined and limit keep the method',
      () async {
        mock.rides['r1'] = ride('card');
        expect(await refused('cash'), PaymentSwitchFailure.locked);
        expect(
          await refused('card', id: mockDeclinedCardId),
          PaymentSwitchFailure.declined,
        );
        expect(
          await refused('card', id: mockBankCheckCardId),
          PaymentSwitchFailure.bankCheck,
        );
        mock.rides['r1']!['paymentSwitches'] = 3;
        expect(await refused('card', id: 'card_2'), PaymentSwitchFailure.limit);
        expect(mock.rides['r1']!['paymentMethod'], 'card');
        expect(mock.rides['r1']!['version'], 3);
      },
    );

    test('an ended ride is refused', () async {
      mock.rides['r1'] = {...ride('cash'), 'status': 'completed'};
      expect(await refused('card', id: 'card_1'), PaymentSwitchFailure.ended);
    });
  });
}

class SocketLikeError implements Exception {
  const SocketLikeError();
}
