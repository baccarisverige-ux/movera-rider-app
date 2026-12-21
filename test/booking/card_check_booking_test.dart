import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/application/card_booking_refusal.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Payment screens D-4a (contract.json#cardPayments.hold): 402 declined /
/// payment_action_required, the bank check through P3's confirmer (called,
/// never copied), and the ONE repeat of POST /trips with paymentMethodId =
/// the pi_ id, a new Idempotency-Key and the rest of the body unchanged.
class _NoActive implements ActiveTripRepository {
  @override
  Future<RideSnapshot?> fetchActive() async => null;
}

class FakeConfirmer implements CardActionConfirmer {
  FakeConfirmer([this.result = const CardActionSucceeded()]);
  CardActionResult result;
  final calls = <String>[];
  Completer<CardActionResult>? gate;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) {
    calls.add(paymentIntentId);
    return gate?.future ?? Future.value(result);
  }
}

ApiError apiError(String reason, {int status = 402, List<String>? details}) =>
    ApiError(
      code: 'conflict',
      message: 'm',
      statusCode: status,
      reason: reason,
      details: details,
    );

const pi = 'pi_3TestIntent';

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

  group('402 details (paymentIntentIdOf, private until the #810 rebase)', () {
    test('the trimmed pi_ id is confirmed', () async {
      for (final details in [
        ['paymentIntentId:$pi'],
        ['x:y', 'paymentIntentId: $pi '],
      ]) {
        final c = FakeConfirmer();
        expect(
          await CardBookingRefusal().handle(
            apiError('payment_action_required', details: details),
            c,
          ),
          isA<CardBookingRetry>(),
        );
        expect(c.calls, [pi], reason: '$details');
      }
    });

    test(
      'absent, empty or not a pi_ id → declined, nothing confirmed',
      () async {
        for (final details in [
          null,
          <String>[],
          ['paymentIntentId:'],
          ['paymentIntentId:   '],
          ['paymentIntentId:seti_1'],
          ['paymentIntentId:pi_ bad'],
          ['pi_3TestIntent'],
        ]) {
          final c = FakeConfirmer();
          expect(
            await CardBookingRefusal().handle(
              apiError('payment_action_required', details: details),
              c,
            ),
            isA<CardBookingDeclined>(),
            reason: '$details',
          );
          expect(c.calls, isEmpty, reason: '$details');
        }
      },
    );
  });

  group('CardBookingRefusal', () {
    test('owner 2026-12-21: the bank check waits for the zoom-out first; '
        'a decline never zooms', () async {
      final log = <String>[];
      final zoom = Completer<void>();
      final c = FakeConfirmer();
      final step = CardBookingRefusal().handle(
        apiError('payment_action_required', details: ['paymentIntentId:$pi']),
        c,
        beforeCheck: () async {
          log.add('zoom');
          await zoom.future;
        },
      );
      await Future<void>.delayed(Duration.zero);
      expect(log, ['zoom']);
      expect(c.calls, isEmpty, reason: 'no bank check while the map moves');
      zoom.complete();
      expect(await step, isA<CardBookingRetry>());
      expect(c.calls, [pi]);
      var zoomed = false;
      await CardBookingRefusal().handle(
        apiError('payment_declined'),
        c,
        beforeCheck: () async => zoomed = true,
      );
      expect(zoomed, isFalse);
    });

    test(
      'payment_declined → declined; card_attempts_blocked → blocked; others → null',
      () async {
        final r = CardBookingRefusal();
        final c = FakeConfirmer();
        expect(
          await r.handle(apiError('payment_declined'), c),
          isA<CardBookingDeclined>(),
        );
        expect(
          await r.handle(apiError('card_attempts_blocked', status: 429), c),
          isA<CardBookingBlocked>(),
        );
        expect(
          await r.handle(apiError('payment_method_off', status: 400), c),
          isNull,
        );
        expect(await r.handle(StateError('x'), c), isNull);
        expect(c.calls, isEmpty);
      },
    );

    for (final (name, result, step) in [
      ('Succeeded', const CardActionSucceeded(), CardBookingRetry),
      ('Failed', const CardActionFailed(declineCode: 'x'), CardBookingDeclined),
      ('CouldNotStart', const CardActionCouldNotStart(), CardBookingDeclined),
      ('Cancelled', const CardActionCancelledByRider(), CardBookingCancelled),
    ]) {
      test('payment_action_required + bank check $name → $step', () async {
        final c = FakeConfirmer(result);
        final s = await CardBookingRefusal().handle(
          apiError('payment_action_required', details: ['paymentIntentId:$pi']),
          c,
        );
        expect(s.runtimeType, step);
        expect(c.calls, [pi]);
        if (s is CardBookingRetry) expect(s.paymentIntentId, pi);
      });
    }

    test(
      'pi missing → declined, no bank check; a second action_required (after the repeat) → declined',
      () async {
        final c = FakeConfirmer();
        final r = CardBookingRefusal();
        expect(
          await r.handle(apiError('payment_action_required'), c),
          isA<CardBookingDeclined>(),
        );
        expect(c.calls, isEmpty);
        final once = CardBookingRefusal();
        final err = apiError(
          'payment_action_required',
          details: ['paymentIntentId:$pi'],
        );
        expect(await once.handle(err, c), isA<CardBookingRetry>());
        expect(await once.handle(err, c), isA<CardBookingDeclined>());
        expect(c.calls, [pi], reason: 'exactly one bank check per booking');
      },
    );

    test('logs never hold the pi_ id', () async {
      final lines = <String>[];
      final original = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      try {
        await CardBookingRefusal().handle(
          apiError('payment_action_required', details: ['paymentIntentId:$pi']),
          FakeConfirmer(),
        );
      } finally {
        debugPrint = original;
      }
      expect(lines, isNotEmpty);
      expect(lines.where((l) => l.contains('pi_')), isEmpty);
    });
  });

  group('the repeat of POST /trips (BookingCoordinator.useCardCheck)', () {
    Future<String> book(
      BookingCoordinator booking, {
      String card = 'card:pm_visa',
      String quote = 'q1',
      double destinationLat = 59.34,
      bool walletFirst = true,
    }) => booking.submitFinding(
      pickupAddress: 'A',
      destinationAddress: 'B',
      pickupLat: 59.3293,
      pickupLng: 18.0686,
      destinationLat: destinationLat,
      destinationLng: 18.07,
      rideType: 'standard',
      price: 120,
      paymentMethod: card,
      quoteId: quote,
      quoteSignedPayload: 'sig',
      quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
      quoteTotalMinor: 12000,
      useWalletFirst: walletFirst,
      walletAmountMinor: 500,
    );

    void freshRide() {
      AppScope.instance.ride
        ..rideId = null
        ..status = RideStatus.idle;
      FindingDriverController.active = null;
    }

    /// POST /trips answers [script] in order ('402' = payment_action_required
    /// with the pi_, 'net' = no answer), then 201.
    (BookingCoordinator, List<Map<String, dynamic>>, List<String?>) wire(
      List<String> script,
    ) {
      final keys = <String?>[];
      final bodies = <Map<String, dynamic>>[];
      final api = ApiClient(
        client: MockClient((req) async {
          keys.add(req.headers['Idempotency-Key']);
          bodies.add(Map<String, dynamic>.from(jsonDecode(req.body) as Map));
          final step = bodies.length <= script.length
              ? script[bodies.length - 1]
              : 'ok';
          if (step == '402') {
            return http.Response(
              jsonEncode({
                'code': 'conflict',
                'message': 'm',
                'reason': 'payment_action_required',
                'details': ['paymentIntentId:$pi'],
              }),
              402,
            );
          }
          if (step == 'net') throw http.ClientException('offline');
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

    test(
      '402 → useCardCheck(pi) → ONE repeat: paymentMethodId = pi_, new key, the rest unchanged; then forgotten',
      () async {
        final (booking, bodies, keys) = wire(['402']);
        expect(await attempt(book(booking)), isA<ApiError>());
        booking.useCardCheck(pi);
        expect(await book(booking), 'r2');
        expect(bodies, hasLength(2));
        expect(bodies[0]['paymentMethodId'], 'pm_visa');
        expect(bodies[1]['paymentMethodId'], pi);
        expect(
          {...bodies[1]}..remove('paymentMethodId'),
          {...bodies[0]}..remove('paymentMethodId'),
          reason: 'same quote, wallet-first, everything else',
        );
        expect(keys[1], isNot(keys[0]), reason: 'a new Idempotency-Key');
        // Consumed: the third POST names the card again.
        freshRide();
        await book(booking);
        expect(bodies.last['paymentMethodId'], 'pm_visa');
      },
    );

    for (final (name, change)
        in <(String, Future<String> Function(BookingCoordinator))>[
          ('another destination', (b) => book(b, destinationLat: 59.5)),
          ('another card', (b) => book(b, card: 'card:pm_mc')),
          ('another quote', (b) => book(b, quote: 'q2')),
          ('another wallet-first choice', (b) => book(b, walletFirst: false)),
        ]) {
      test(
        'a bank check never rides along with $name: no pi_ in the body',
        () async {
          final (booking, bodies, _) = wire(['402']);
          await attempt(book(booking));
          booking.useCardCheck(pi);
          await attempt(change(booking));
          expect(bodies, hasLength(2));
          expect(bodies[1]['paymentMethodId'], isNot(pi));
          expect(jsonEncode(bodies[1]), isNot(contains('pi_')));
          // Dropped, not kept for later: the same booking again has none.
          freshRide();
          await attempt(book(booking));
          expect(bodies.last['paymentMethodId'], 'pm_visa');
        },
      );
    }

    test(
      'a pay-in-car booking after a stored pi_ → no paymentMethodId at all',
      () async {
        final (booking, bodies, _) = wire(['402']);
        await attempt(book(booking));
        booking.useCardCheck(pi);
        await attempt(book(booking, card: 'cash'));
        expect(bodies.last.containsKey('paymentMethodId'), isFalse);
        expect(jsonEncode(bodies.last), isNot(contains('pi_')));
        // Dropped, not kept: a card booking after it names the card only.
        freshRide();
        await attempt(book(booking));
        expect(bodies.last['paymentMethodId'], 'pm_visa');
        expect(jsonEncode(bodies.last), isNot(contains('pi_')));
      },
    );

    test('sign-out (the memory wipe) forgets the app\'s bank check', () async {
      final scoped = AppScope.instance.booking;
      // Any card booking makes the next bank check belong to it.
      await attempt(book(scoped));
      scoped.useCardCheck(pi);
      expect(scoped.holdsCardCheck, isTrue);
      UserDataWipe.resetInMemory();
      expect(scoped.holdsCardCheck, isFalse);
    });

    test('after Close (clearCardCheck) the same booking has no pi_', () async {
      final (booking, bodies, _) = wire(['402']);
      await attempt(book(booking));
      booking.useCardCheck(pi);
      booking.clearCardCheck();
      await attempt(book(booking));
      expect(bodies.last['paymentMethodId'], 'pm_visa');
    });

    test('older than 60 seconds → dropped; younger → used', () async {
      var now = DateTime(2026, 12, 17, 12);
      final (booking, bodies, _) = wire(['402', '402']);
      booking.cardCheckClock = () => now;
      await attempt(book(booking));
      booking.useCardCheck(pi);
      now = now.add(const Duration(seconds: 61));
      await attempt(book(booking));
      expect(bodies[1]['paymentMethodId'], 'pm_visa');
      booking.useCardCheck(pi);
      now = now.add(const Duration(seconds: 59));
      await attempt(book(booking));
      expect(bodies[2]['paymentMethodId'], pi);
    });

    test(
      'the repeat lost to the network → a further retry has no pi_',
      () async {
        final (booking, bodies, _) = wire(['402', 'net', 'net', 'net']);
        await attempt(book(booking));
        booking.useCardCheck(pi);
        expect(await attempt(book(booking)), isNot(isA<String>()));
        final sentWithPi = bodies.where((b) => b['paymentMethodId'] == pi);
        expect(sentWithPi, isNotEmpty);
        final before = bodies.length;
        freshRide();
        await attempt(book(booking));
        expect(bodies.length, greaterThan(before));
        expect(bodies.last['paymentMethodId'], 'pm_visa');
      },
    );

    test(
      'useCardCheck before any card booking → nothing is sent with a pi_',
      () async {
        final (booking, bodies, _) = wire(const []);
        booking.useCardCheck(pi);
        await attempt(book(booking));
        expect(bodies.single['paymentMethodId'], 'pm_visa');
      },
    );
  });
}
