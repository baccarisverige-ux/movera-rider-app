import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract v0.18.227 step A BUSINESS-ALL-METHODS (owner 2026-12-15 option
/// A): with the Business switch on, every POST /trips the app sends (ride
/// now and booked for later) carries `rideProfile: business`, read from
/// RideProfileChoice at booking time. With Personal nothing is added, so the
/// personal request stays exactly as before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.movera.test',
  );
  final soon = DateTime.now().toUtc().add(const Duration(minutes: 5));

  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Map<String, Object?> liveTrip() => {
    'tripId': 'trp_1',
    'rideId': 'trp_1',
    'status': 'searching',
    'version': 3,
    'sequence': 2,
    'kind': 'live',
    'createdAt': '2026-12-16T10:00:00Z',
    'updatedAt': '2026-12-16T10:00:00Z',
    'acceptedAt': null,
    'riderId': 'rdr_1',
    'zoneId': 'Z001',
    'categoryId': 'economy',
    'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
    'dropoff': {'lat': 59.3143, 'lng': 18.0735, 'address': 'Medborgarplatsen'},
    'stops': <Object>[],
    'fare': {'amountMinor': 9500, 'currency': 'SEK'},
    'fareLines': <Object>[],
    'paymentMethod': 'cash',
    'ratingStatus': 'not_requested',
    'pinRequired': false,
  };

  var quoteNo = 0;
  Map<String, Object?> quotes() => {
    'quotes': [
      {
        'quoteId': 'qte_book_${quoteNo++}',
        'categoryId': 'economy',
        'total': {'amountMinor': 9500, 'currency': 'SEK'},
        'fareLines': [
          {
            'code': 'base',
            'amount': {'currency': 'SEK', 'amountMinor': 2900},
          },
          {
            'code': 'distance',
            'amount': {'currency': 'SEK', 'amountMinor': 3139},
          },
        ],
        'expiresAt': soon.toIso8601String(),
        'pickup': {'lat': 59.3326, 'lng': 18.0649, 'address': 'Sergels torg'},
        'dropoff': {
          'lat': 59.3143,
          'lng': 18.0735,
          'address': 'Medborgarplatsen',
        },
        'stops': <Object>[],
        'surgeMultiplier': 1,
      },
    ],
    'zoneId': 'Z001',
  };

  late List<http.Request> requests;
  ApiClient api() {
    requests = [];
    return ApiClient(
      env: staging,
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/quotes') return json(quotes(), 201);
        return json(liveTrip(), 201);
      }),
    );
  }

  Map<String, dynamic> lastTripBody() =>
      jsonDecode(requests.lastWhere((r) => r.url.path == '/api/v1/trips').body)
          as Map<String, dynamic>;

  Future<void> bookNow(ApiClient client) async {
    final quoted = await ApiQuoteRepository(api: client).quote(
      rideType: 'economy',
      distanceMeters: 2500,
      pickup: 'Sergels torg',
      destination: 'Medborgarplatsen',
      pickupPoint: const GeoPoint(59.3326, 18.0649),
      destinationPoint: const GeoPoint(59.3143, 18.0735),
    );
    await BookingCoordinator(api: client).submitFinding(
      pickupAddress: 'Sergels torg',
      destinationAddress: 'Medborgarplatsen',
      pickupLat: 59.3326,
      pickupLng: 18.0649,
      destinationLat: 59.3143,
      destinationLng: 18.0735,
      rideType: 'economy',
      price: 95,
      paymentMethod: 'cash',
      quoteId: quoted.id,
      quoteExpiresAt: quoted.expiresAt,
      quoteTotalMinor: quoted.totalMinor,
      quoteCurrency: quoted.currency,
    );
  }

  Future<void> resetRide() async {
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..restoreFromBackend(RideStatus.idle);
    await RideSnapshotStore.clear();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await resetRide();
  });

  group('ride now', () {
    test('Business on: POST /trips carries rideProfile business', () async {
      await RideProfileChoice.save(true);
      await bookNow(api());
      expect(lastTripBody()['rideProfile'], 'business');
      expect(lastTripBody()['paymentMethod'], 'cash');
    });

    test('Personal: no rideProfile key (the request is as before)', () async {
      await RideProfileChoice.save(false);
      await bookNow(api());
      expect(lastTripBody().containsKey('rideProfile'), isFalse);
    });

    test(
      'read at booking time: a switch made after the last booking counts',
      () async {
        await RideProfileChoice.save(false);
        await bookNow(api());
        expect(lastTripBody().containsKey('rideProfile'), isFalse);
        await resetRide();
        await RideProfileChoice.save(true);
        await bookNow(api());
        expect(lastTripBody()['rideProfile'], 'business');
      },
    );

    test('Business flag off in the build: never sent', () async {
      final before = AppScope.instance.flags;
      AppScope.instance.flags = const FeatureFlags(
        enableBusinessProfile: false,
      );
      addTearDown(() => AppScope.instance.flags = before);
      await RideProfileChoice.save(true);
      await bookNow(api());
      expect(lastTripBody().containsKey('rideProfile'), isFalse);
    });
  });

  group('booked for later', () {
    Map<String, Object?> scheduledTrip() => {
      ...liveTrip(),
      'kind': 'scheduled',
      'status': 'requested',
      'scheduledAt': '2026-12-18T08:00:00Z',
      'version': 2,
      'fare': {'amountMinor': 24200, 'currency': 'SEK'},
    };

    ApiReservationRepository repo() {
      requests = [];
      return ApiReservationRepository(
        api: ApiClient(
          env: staging,
          client: MockClient((request) async {
            requests.add(request);
            if (request.url.path == '/api/v1/quotes') {
              return json({
                'quotes': [
                  {
                    'quoteId': 'qte_1',
                    'categoryId': 'economy',
                    'total': {'amountMinor': 24200, 'currency': 'SEK'},
                  },
                ],
              });
            }
            return json(scheduledTrip(), 201);
          }),
        ),
      );
    }

    final draft = ReservationDraft(
      scheduledPickupAt: DateTime.utc(2026, 12, 18, 8),
      pickup: const ReservationPlace(
        label: 'Sergels torg',
        lat: 59.3326,
        lng: 18.0649,
      ),
      destination: const ReservationPlace(
        label: 'Medborgarplatsen',
        lat: 59.3143,
        lng: 18.0735,
      ),
      categoryId: 'economy',
      categoryName: 'Economy',
      categoryImage: '',
      price: 242,
      paymentMethod: 'Cash',
    );

    test(
      'Business on: the scheduled POST /trips carries rideProfile business',
      () async {
        await RideProfileChoice.save(true);
        await repo().createReservation(draft);
        expect(lastTripBody()['kind'], 'scheduled');
        expect(lastTripBody()['rideProfile'], 'business');
      },
    );

    test('Personal: the scheduled POST /trips has no rideProfile', () async {
      await RideProfileChoice.save(false);
      await repo().createReservation(draft);
      expect(lastTripBody().containsKey('rideProfile'), isFalse);
    });
  });
}
