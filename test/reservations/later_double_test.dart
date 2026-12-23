import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';

/// L-LATER-DOUBLE (contract 0.18.247 bookLater.sameBooked, server #483):
/// the same later ride booked again within 2 minutes is answered 200 with
/// the ride already booked, not 201, and nothing new is booked. The app
/// tells the rider (SameRideBookedException carries that ride); a real
/// second car is one more booking with anotherCar: true, a new price and a
/// new Idempotency-Key.
void main() {
  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  final at = DateTime.utc(2026, 12, 24, 8);
  const pickup = ReservationPlace(
    label: 'Sergels torg',
    lat: 59.33,
    lng: 18.06,
  );
  const dropoff = ReservationPlace(label: 'Arlanda', lat: 59.65, lng: 17.92);

  Map<String, Object?> trip(String id) => {
    'tripId': id,
    'kind': 'scheduled',
    'status': 'requested',
    'version': 1,
    'categoryId': 'economy',
    'scheduledAt': '2026-12-24T08:00:00Z',
    'createdAt': '2026-12-23T06:50:00Z',
    'pickup': {'address': 'Sergels torg', 'lat': 59.33, 'lng': 18.06},
    'dropoff': {'address': 'Arlanda', 'lat': 59.65, 'lng': 17.92},
    'stops': <Object>[],
    'fare': {'amountMinor': 24200, 'currency': 'SEK'},
    'paymentMethod': 'cash',
  };

  late List<http.Request> trips;
  late List<int> answers;

  ApiReservationRepository repo() {
    trips = [];
    var n = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/quotes') {
        return http.Response(
          jsonEncode({
            'quotes': [
              {
                'quoteId': 'qte_${++n}',
                'categoryId': 'economy',
                'total': {'amountMinor': 24200, 'currency': 'SEK'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      trips.add(request);
      final status = answers.removeAt(0);
      return http.Response(
        jsonEncode(trip(status == 200 ? 'trp_first' : 'trp_${trips.length}')),
        status,
        headers: {'content-type': 'application/json'},
      );
    });
    return ApiReservationRepository(
      api: ApiClient(client: client, env: staging),
    );
  }

  ReservationDraft draft({bool anotherCar = false}) => ReservationDraft(
    scheduledPickupAt: at,
    pickup: pickup,
    destination: dropoff,
    categoryId: 'economy',
    categoryName: 'Economy',
    categoryImage: '',
    price: 242,
    paymentMethod: 'Cash',
    anotherCar: anotherCar,
  );

  Map<String, dynamic> body(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  test('201: a new ride, no anotherCar sent', () async {
    answers = [201];
    final r = repo();
    final booked = await r.createReservation(draft());
    expect(booked.reservationId, 'trp_1');
    expect(body(trips.single).containsKey('anotherCar'), isFalse);
  });

  test('200: the ride already booked is told, nothing new', () async {
    answers = [200];
    final r = repo();
    await expectLater(
      r.createReservation(draft()),
      throwsA(
        isA<SameRideBookedException>().having(
          (e) => e.ride.reservationId,
          'ride',
          'trp_first',
        ),
      ),
    );
    expect(trips, hasLength(1));
  });

  test('one more car: anotherCar true, a new price and a new key', () async {
    answers = [200, 201];
    final r = repo();
    await expectLater(
      r.createReservation(draft()),
      throwsA(isA<SameRideBookedException>()),
    );
    final second = await r.createReservation(draft(anotherCar: true));
    expect(second.reservationId, 'trp_2');
    expect(trips, hasLength(2));
    expect(body(trips[1])['anotherCar'], isTrue);
    expect(body(trips[1])['quoteId'], isNot(body(trips[0])['quoteId']));
    expect(
      trips[1].headers['Idempotency-Key'],
      isNot(trips[0].headers['Idempotency-Key']),
    );
  });
}
