import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/payments/domain/wallet_agreement.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Payment screens D-4b commit 2 (contract.json#cardPayments.walletAgreement
/// .rule): POST /trips of an Apple Pay / Google Pay ride carries
/// walletAgreement {version, accepted: true}; every POST of the same booking
/// carries it (lost-answer retry: the same body byte for byte under the same
/// key; price ask repeat; bank-check repeat), another booking or method never
/// does, and a pay-in-car or card booking is byte for byte as before.
class _NoActive implements ActiveTripRepository {
  @override
  Future<RideSnapshot?> fetchActive() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    GuestRiderDraft.instance.clear();
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle;
  });

  void freshRide() {
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle;
    FindingDriverController.active = null;
  }

  Future<String> book(
    BookingCoordinator booking, {
    String method = 'apple',
    String quote = 'q1',
    bool priceAccepted = false,
  }) => booking.submitFinding(
    pickupAddress: 'A',
    destinationAddress: 'B',
    pickupLat: 59.3293,
    pickupLng: 18.0686,
    destinationLat: 59.34,
    destinationLng: 18.07,
    rideType: 'standard',
    price: 120,
    paymentMethod: method,
    quoteId: quote,
    quoteSignedPayload: 'sig',
    quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
    quoteTotalMinor: 12000,
    agreedQuoteId: quote,
    priceAccepted: priceAccepted,
  );

  /// POST /trips answers [script] in order ('net' = no answer, 'ask' = 409
  /// price_changed_ask, 'old' = 409 wallet_agreement_outdated), then 201.
  (BookingCoordinator, List<String>, List<String?>) wire(List<String> script) {
    final keys = <String?>[];
    final bodies = <String>[];
    final api = ApiClient(
      client: MockClient((req) async {
        keys.add(req.headers['Idempotency-Key']);
        bodies.add(req.body);
        final step = bodies.length <= script.length
            ? script[bodies.length - 1]
            : 'ok';
        if (step == 'net') throw http.ClientException('offline');
        if (step == 'ask' || step == 'old') {
          return http.Response(
            jsonEncode({
              'code': 'conflict',
              'message': 'm',
              'reason': step == 'ask'
                  ? 'price_changed_ask'
                  : 'wallet_agreement_outdated',
              if (step == 'ask')
                'details': [
                  'freshTotal:{"amountMinor":13000,"currency":"SEK"}',
                ],
            }),
            409,
          );
        }
        return http.Response(
          jsonEncode({
            'ride': {
              'id': 'r${bodies.length}',
              'status': 'searching',
              'version': 1,
            },
          }),
          201,
        );
      }),
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
    );
    return (
      BookingCoordinator(api: api, activeTrips: _NoActive()),
      bodies,
      keys,
    );
  }

  Future<Object> attempt(Future<String> f) =>
      f.then<Object>((v) => v, onError: (Object e) => e);

  Map<String, dynamic> json(String body) =>
      Map<String, dynamic>.from(jsonDecode(body) as Map);

  test('the wire names of the wallets', () {
    expect(walletWireOf('apple'), 'apple_pay');
    expect(walletWireOf('apple_pay'), 'apple_pay');
    expect(walletWireOf('google'), 'google_pay');
    expect(walletWireOf('google_pay'), 'google_pay');
    for (final other in ['cash', 'card', 'card:pm_1', 'cards', 'wallet']) {
      expect(walletWireOf(other), isNull, reason: other);
    }
  });

  test(
    'an Apple Pay booking carries walletAgreement {version, accepted}',
    () async {
      final (booking, bodies, _) = wire(const []);
      booking.useWalletAgreement(1, 'apple_pay');
      await book(booking);
      expect(json(bodies.single)['paymentMethod'], 'apple_pay');
      expect(json(bodies.single)['walletAgreement'], {
        'version': 1,
        'accepted': true,
      });
    },
  );

  test(
    'lost answer: the retry is the same body byte for byte, same key',
    () async {
      final (booking, bodies, keys) = wire(['net', 'net', 'net', 'net']);
      booking.useWalletAgreement(1, 'apple_pay');
      await attempt(book(booking));
      await attempt(book(booking));
      expect(bodies.length, greaterThanOrEqualTo(2));
      expect(bodies.toSet(), hasLength(1), reason: 'byte for byte');
      expect(keys.toSet(), hasLength(1), reason: 'the same Idempotency-Key');
      expect(json(bodies.last)['walletAgreement'], {
        'version': 1,
        'accepted': true,
      });
    },
  );

  test('price ask repeat (same quote, priceAccepted) carries it too', () async {
    final (booking, bodies, keys) = wire(['ask']);
    booking.useWalletAgreement(1, 'apple_pay');
    await attempt(book(booking));
    await book(booking, priceAccepted: true);
    expect(bodies, hasLength(2));
    expect(json(bodies[1])['walletAgreement'], {
      'version': 1,
      'accepted': true,
    });
    expect(json(bodies[1])['priceAccepted'], isTrue);
    expect(keys[1], isNot(keys[0]));
  });

  test('a new version after 409 outdated goes with the resend', () async {
    final (booking, bodies, _) = wire(['old']);
    booking.useWalletAgreement(1, 'apple_pay');
    await attempt(book(booking));
    booking.useWalletAgreement(2, 'apple_pay');
    await book(booking);
    expect(json(bodies[0])['walletAgreement']['version'], 1);
    expect(json(bodies[1])['walletAgreement']['version'], 2);
  });

  test('another booking (another quote) never carries it', () async {
    final (booking, bodies, _) = wire(['net']);
    booking.useWalletAgreement(1, 'apple_pay');
    await attempt(book(booking));
    freshRide();
    await attempt(book(booking, quote: 'q2'));
    expect(json(bodies.last).containsKey('walletAgreement'), isFalse);
    expect(booking.holdsWalletAgreement, isFalse, reason: 'dropped');
  });

  test('another wallet than the one agreed: not sent, dropped', () async {
    final (booking, bodies, _) = wire(const []);
    booking.useWalletAgreement(1, 'google_pay');
    await book(booking);
    expect(json(bodies.single).containsKey('walletAgreement'), isFalse);
    expect(booking.holdsWalletAgreement, isFalse);
  });

  for (final method in ['cash', 'card:pm_visa', 'wallet']) {
    test(
      '$method after a stored agreement: body byte for byte as without one',
      () async {
        final (plain, plainBodies, _) = wire(const []);
        await book(plain, method: method);
        freshRide();
        final (booking, bodies, _) = wire(const []);
        booking.useWalletAgreement(1, 'apple_pay');
        await book(booking, method: method);
        expect(bodies.single, plainBodies.single);
        expect(bodies.single, isNot(contains('walletAgreement')));
      },
    );
  }

  test(
    'cleared with the flow (clearCardCheck): the next POST has none',
    () async {
      final (booking, bodies, _) = wire(const []);
      booking.useWalletAgreement(1, 'apple_pay');
      booking.clearCardCheck();
      await book(booking);
      expect(json(bodies.single).containsKey('walletAgreement'), isFalse);
    },
  );

  test('sign-out (the memory wipe) forgets it', () {
    final scoped = AppScope.instance.booking;
    scoped.useWalletAgreement(1, 'apple_pay');
    expect(scoped.holdsWalletAgreement, isTrue);
    UserDataWipe.resetInMemory();
    expect(scoped.holdsWalletAgreement, isFalse);
  });
}
