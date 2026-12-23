import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract 0.18.252 (1b), bookLater.rider.changeCardHold: POST
/// /trips/{tripId}/reschedule of a card ride to a dearer ride holds the
/// rest first. The bank wants a check: 402 payment_action_required; "the
/// same change sent again after the bank's check finds its own waiting
/// hold". Refused (by the card or the check): nothing changes, and the
/// rider reads the words of L-RESCHEDULE-402-WORDS.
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
  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  setUp(() => L10n.use('en'));

  Map<String, Object?> trip({int version = 4, int fare = 24200}) => {
    'tripId': 'trp_1',
    'kind': 'scheduled',
    'status': 'requested',
    'version': version,
    'categoryId': 'economy',
    'scheduledAt': '2026-11-05T08:00:00Z',
    'createdAt': '2026-11-05T05:00:00Z',
    'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'fare': {'amountMinor': fare, 'currency': 'SEK'},
    'paymentMethod': 'card',
    'paymentMethodId': 'pm_visa',
  };
  const quotes = {
    'quotes': [
      {
        'quoteId': 'qte_1',
        'categoryId': 'economy',
        'total': {'amountMinor': 26700, 'currency': 'SEK'},
      },
    ],
  };
  const bankCheck = {
    'code': 'conflict',
    'message': 'Your bank asks you to confirm this payment.',
    'reason': 'payment_action_required',
    'details': ['paymentIntentId:pi_9'],
  };

  late List<http.Request> changes;
  ApiReservationRepository repo(
    CardActionConfirmer confirmer, {
    required List<(int, Object)> answers,
  }) {
    changes = [];
    var next = 0;
    return ApiReservationRepository(
      api: ApiClient(
        env: staging,
        client: MockClient((request) async {
          final path = request.url.path;
          final (code, body) = path == '/api/v1/quotes'
              ? (200, quotes)
              : path.endsWith('/reschedule')
              ? answers[next++]
              : (200, trip());
          if (path.endsWith('/reschedule')) changes.add(request);
          return http.Response(
            jsonEncode(body),
            code,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
      confirmer: confirmer,
    );
  }

  test('the bank\'s check opens once, then the same change goes again '
      '(same body, same key) and the ride is changed', () async {
    final confirmer = _Confirmer(const CardActionSucceeded());
    final r = repo(
      confirmer,
      answers: [(402, bankCheck), (200, trip(version: 6, fare: 26700))],
    );
    final changed = await r.updateReservation(
      'trp_1',
      const ReservationPatch(price: 267),
    );
    expect(confirmer.asked, ['pi_9']);
    expect(changes, hasLength(2));
    expect(changes[1].body, changes[0].body);
    expect(
      changes[1].headers['Idempotency-Key'],
      changes[0].headers['Idempotency-Key'],
    );
    expect(changed.price, 267);
  });

  test(
    'the rider closes the check: nothing changes, the check words',
    () async {
      final confirmer = _Confirmer(const CardActionCancelledByRider());
      final r = repo(confirmer, answers: [(402, bankCheck)]);
      Object? error;
      try {
        await r.updateReservation('trp_1', const ReservationPatch(price: 267));
      } catch (e) {
        error = e;
      }
      expect(confirmer.asked, ['pi_9']);
      expect(changes, hasLength(1));
      expect(
        reservationErrorMessage(error!, ReservationAction.edit),
        L10n.current.resErrEditCardCheck,
      );
    },
  );

  test('the card is declined after the check: nothing changes, the '
      'declined words', () async {
    final confirmer = _Confirmer(const CardActionSucceeded());
    final r = repo(
      confirmer,
      answers: [
        (402, bankCheck),
        (
          402,
          {
            'code': 'conflict',
            'message': 'Declined.',
            'reason': 'payment_declined',
          },
        ),
      ],
    );
    Object? error;
    try {
      await r.updateReservation('trp_1', const ReservationPatch(price: 267));
    } catch (e) {
      error = e;
    }
    expect(error, isA<ApiError>());
    expect(
      reservationErrorMessage(error!, ReservationAction.edit),
      L10n.current.resErrEditCardDeclined,
    );
  });
}
