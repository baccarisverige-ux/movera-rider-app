import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';

/// P3 step 8 point 4 (Fable: the ONE generic 3-D Secure helper; P2b reuses
/// it for ride holds and method switch): input = paymentIntentId only; GET
/// /rider/cards/intents/{id} (CardPaymentIntentSecret) -> the card's next
/// action -> succeeded / failed / cancelledByRider / couldNotStart. No
/// texts, no navigation inside.
ApiClient _api(Future<http.Response> Function(http.Request r) handler) =>
    ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(handler),
    );

http.Response _intent({String status = 'requires_action', String? key}) =>
    http.Response(
      jsonEncode({
        'paymentIntentId': 'pi_9',
        'clientSecret': 'pi_9_secret_x',
        'status': status,
        'publishableKey': ?key,
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

void main() {
  test(
    'reads the intent and runs the next action with its client secret',
    () async {
      final paths = <String>[];
      final handled = <(String, String?)>[];
      final confirmer = StripeCardActionConfirmer(
        api: _api((r) async {
          paths.add(r.url.path);
          return _intent(key: 'pk_test_1');
        }),
        nextAction: (secret, key) async {
          handled.add((secret, key));
          return const CardActionSucceeded();
        },
      );
      expect(await confirmer.confirm('pi_9'), isA<CardActionSucceeded>());
      expect(paths, ['/api/v1/rider/cards/intents/pi_9']);
      expect(handled, [('pi_9_secret_x', 'pk_test_1')]);
    },
  );

  test('the result of the next action is passed through', () async {
    for (final result in const <CardActionResult>[
      CardActionFailed(declineCode: 'card_declined'),
      CardActionCancelledByRider(),
    ]) {
      final confirmer = StripeCardActionConfirmer(
        api: _api((r) async => _intent()),
        nextAction: (_, _) async => result,
      );
      expect(await confirmer.confirm('pi_9'), same(result));
    }
  });

  test(
    'the intent cannot be read (404, network) or the id is empty: couldNotStart, no next action',
    () async {
      var ran = false;
      Future<CardActionResult> next(String s, String? k) async {
        ran = true;
        return const CardActionSucceeded();
      }

      final missing = StripeCardActionConfirmer(
        api: _api(
          (r) async => http.Response(
            jsonEncode({
              'code': 'not_found',
              'message': 'x',
              'requestId': 'r',
              'retryable': false,
              'reason': 'payment_not_found',
            }),
            404,
          ),
        ),
        nextAction: next,
      );
      expect(await missing.confirm('pi_9'), isA<CardActionCouldNotStart>());
      final offline = StripeCardActionConfirmer(
        api: _api((r) async => throw http.ClientException('offline')),
        nextAction: next,
      );
      expect(await offline.confirm('pi_9'), isA<CardActionCouldNotStart>());
      expect(await missing.confirm('  '), isA<CardActionCouldNotStart>());
      expect(ran, isFalse);
    },
  );

  test('a next action that throws is couldNotStart, never a crash', () async {
    final confirmer = StripeCardActionConfirmer(
      api: _api((r) async => _intent()),
      nextAction: (_, _) async => throw StateError('no stripe'),
    );
    expect(await confirmer.confirm('pi_9'), isA<CardActionCouldNotStart>());
  });

  test(
    'confirm() never throws: every failure is a result (Fable step-8)',
    () async {
      final throwers = <Object>[
        StateError('x'),
        ArgumentError('x'),
        const FormatException('x'),
        Exception('x'),
        'a string',
      ];
      for (final thrown in throwers) {
        final viaApi = StripeCardActionConfirmer(
          api: _api((r) async => throw thrown),
          nextAction: (_, _) async => const CardActionSucceeded(),
        );
        await expectLater(
          viaApi.confirm('pi_9'),
          completion(isA<CardActionResult>()),
          reason: '$thrown',
        );
        final viaNext = StripeCardActionConfirmer(
          api: _api((r) async => _intent()),
          nextAction: (_, _) async => throw thrown,
        );
        await expectLater(
          viaNext.confirm('pi_9'),
          completion(isA<CardActionCouldNotStart>()),
          reason: '$thrown',
        );
      }
      // A body that is not the contract's shape.
      final junk = StripeCardActionConfirmer(
        api: _api(
          (r) async => http.Response(
            '{"clientSecret": 7}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
        nextAction: (_, _) async => const CardActionSucceeded(),
      );
      expect(await junk.confirm('pi_9'), isA<CardActionCouldNotStart>());
    },
  );
}
