// L-RIDER-LARGE-TEXT-20, owner rule 12:33 ("no demo anymore"): the booked
// ride page at large text, fed by the server's own answers (GET
// /api/v1/trips and GET /api/v1/trips/{id}, read by
// ApiReservationRepository), not by the local demo store. Nothing may run
// over its edge, and the server's driver, car and plate are on the page.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';

import 'large_text_screens.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

Map<String, Object?> _trip() => {
  'tripId': 'trp_booked_1',
  'kind': 'scheduled',
  'status': 'accepted',
  'version': 2,
  'categoryId': 'economy',
  'paymentMethod': 'cash',
  'scheduledAt': '2027-01-14T08:00:00.000Z',
  'createdAt': '2026-12-24T08:00:00.000Z',
  'fare': {'amountMinor': 52200, 'currency': 'SEK'},
  'pickup': {
    'address': 'Sergels torg 1, 111 57 Stockholm',
    'lat': 59.3326,
    'lng': 18.0649,
  },
  'dropoff': {'address': 'Arlanda Terminal 5', 'lat': 59.6498, 'lng': 17.9238},
  'stops': <Object>[],
  'driver': {
    'driverId': 'drv_1',
    'firstName': 'Amina',
    'rating': 4.9,
    'vehicle': {
      'vehicleId': 'veh_1',
      'make': 'Volvo',
      'model': 'EX40',
      'color': 'White',
      'plate': 'ABC 123',
      'categoryId': 'economy',
    },
  },
};

Future<ReservationController> _fromServer() async {
  final client = MockClient((request) async {
    final one = request.url.path.endsWith('/trp_booked_1');
    return http.Response(
      jsonEncode(
        one
            ? _trip()
            : {
                'items': [_trip()],
              },
      ),
      200,
      headers: {'content-type': 'application/json'},
    );
  });
  final repo = ApiReservationRepository(
    api: ApiClient(client: client, env: _env),
  );
  await repo.hydrate();
  return ReservationController(store: repo);
}

void main() {
  for (final phone in phones.take(2)) {
    for (final text in const [1.6, 2.0, 3.12]) {
      for (final language in const ['en', 'sv', 'fr']) {
        testWidgets('booked ride from the server, ${phone.$1.width.toInt()} '
            'text $text $language: nothing runs over', (t) async {
          final seen = <String>[];
          final old = FlutterError.onError;
          FlutterError.onError = (d) {
            final s = d.exceptionAsString();
            if (s.contains('overflowed')) {
              seen.add(s.split('\n').first);
            } else {
              old?.call(d);
            }
          };
          try {
            final c = await t.runAsync(_fromServer);
            await pumpLargeTextScreen(
              t,
              UpcomingReservationPage(
                reservationId: 'trp_booked_1',
                controller: c!,
              ),
              phone,
              text,
              language,
            );
            await t.scrollUntilVisible(
              find.text('ABC 123'),
              120,
              scrollable: find.byType(Scrollable).first,
            );
            await largeTextFrames(t);
            expect(find.text('Amina'), findsOneWidget);
          } finally {
            FlutterError.onError = old;
          }
          expect(seen, isEmpty);
        });
      }
    }
  }
}
