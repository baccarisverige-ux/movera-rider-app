// Guest booking R1 (contract v0.18.205): a booked ride (POST /trips kind
// scheduled) carries guestName; the scheduled quote never does; the
// server's guestName is read back from the trip list.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';

void main() {
  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  final at = DateTime.utc(2026, 11, 5, 8);
  const pickup = ReservationPlace(label: 'A', lat: 59.3326, lng: 18.0649);
  const dropoff = ReservationPlace(label: 'B', lat: 59.3143, lng: 18.0735);

  Map<String, Object?> trip({String? guestName}) => {
    'tripId': 'trp_1',
    'kind': 'scheduled',
    'status': 'requested',
    'version': 2,
    'categoryId': 'economy',
    'scheduledAt': '2026-11-05T08:00:00Z',
    'createdAt': '2026-11-05T05:00:00Z',
    'pickup': {'address': 'A', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'B', 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'fare': {'amountMinor': 24200, 'currency': 'SEK'},
    'paymentMethod': 'cash',
    if (guestName != null) 'guestName': guestName,
  };

  late List<http.Request> requests;
  ApiReservationRepository repo({String? answerGuest}) {
    requests = [];
    return ApiReservationRepository(
      api: ApiClient(
        env: staging,
        client: MockClient((request) async {
          requests.add(request);
          final quote = request.url.path == '/api/v1/quotes';
          final body = quote
              ? {
                  'quotes': [
                    {
                      'quoteId': 'qte_1',
                      'categoryId': 'economy',
                      'total': {'amountMinor': 24200, 'currency': 'SEK'},
                    },
                  ],
                }
              : request.method == 'GET'
              ? {
                  'items': [trip(guestName: answerGuest)],
                }
              : trip(guestName: answerGuest);
          return http.Response(
            jsonEncode(body),
            quote || request.method == 'GET' ? 200 : 201,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
  }

  ReservationDraft draft({String? guestName}) => ReservationDraft(
    scheduledPickupAt: at,
    pickup: pickup,
    destination: dropoff,
    categoryId: 'economy',
    categoryName: 'Economy',
    categoryImage: '',
    price: 242,
    paymentMethod: 'Cash',
    guestName: guestName,
  );

  setUp(GuestNames.instance.clearForTest);

  test('guest: POST /trips has guestName, the quote has none', () async {
    final r = repo(answerGuest: 'Ali Omar');
    final booked = await r.createReservation(draft(guestName: 'Ali Omar'));
    final quote = jsonDecode(requests[0].body) as Map<String, dynamic>;
    final book = jsonDecode(requests[1].body) as Map<String, dynamic>;
    expect(quote.containsKey('guestName'), isFalse);
    expect(book['guestName'], 'Ali Omar');
    expect(GuestNames.instance.of(booked.reservationId), 'Ali Omar');
  });

  test('me: no guestName anywhere', () async {
    final r = repo();
    await r.createReservation(draft());
    for (final q in requests) {
      expect(q.body, isNot(contains('guestName')));
    }
  });

  test('the trip list reads guestName back', () async {
    final r = repo(answerGuest: 'Ali Omar');
    await r.hydrate();
    expect(GuestNames.instance.of('trp_1'), 'Ali Omar');
  });
}
