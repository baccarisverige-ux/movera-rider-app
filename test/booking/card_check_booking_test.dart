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
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/application/card_booking_refusal.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/payment_action_details.dart';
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

  group('402 details helper', () {
    test('reads the pi_ id; missing or malformed → null', () {
      expect(
        paymentIntentIdOf(
          apiError('payment_action_required', details: ['paymentIntentId:$pi']),
        ),
        pi,
      );
      expect(
        paymentIntentIdOf(
          apiError(
            'payment_action_required',
            details: ['x:y', 'paymentIntentId: $pi '],
          ),
        ),
        pi,
      );
      for (final details in [
        null,
        <String>[],
        ['paymentIntentId:'],
        ['paymentIntentId:seti_1'],
        ['paymentIntentId:pi_ bad'],
        ['pi_3TestIntent'],
      ]) {
        expect(
          paymentIntentIdOf(
            apiError('payment_action_required', details: details),
          ),
          isNull,
          reason: '$details',
        );
      }
    });
  });

  group('CardBookingRefusal', () {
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
    Future<String> book(BookingCoordinator booking) => booking.submitFinding(
      pickupAddress: 'A',
      destinationAddress: 'B',
      pickupLat: 59.3293,
      pickupLng: 18.0686,
      destinationLat: 59.34,
      destinationLng: 18.07,
      rideType: 'standard',
      price: 120,
      paymentMethod: 'card:pm_visa',
      quoteId: 'q1',
      quoteSignedPayload: 'sig',
      quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
      quoteTotalMinor: 12000,
      useWalletFirst: true,
      walletAmountMinor: 500,
    );

    test(
      '402 → useCardCheck(pi) → ONE repeat: paymentMethodId = pi_, new key, the rest unchanged; then forgotten',
      () async {
        final keys = <String?>[];
        final bodies = <Map<String, dynamic>>[];
        var answer = 0;
        final api = ApiClient(
          client: MockClient((req) async {
            keys.add(req.headers['Idempotency-Key']);
            bodies.add(Map<String, dynamic>.from(jsonDecode(req.body) as Map));
            answer++;
            if (answer == 1) {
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
            return http.Response(
              jsonEncode({
                'ride': {'id': 'r$answer', 'status': 'searching', 'version': 1},
              }),
              201,
            );
          }),
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
        );
        final booking = BookingCoordinator(api: api, activeTrips: _NoActive());
        final first = await book(
          booking,
        ).then<Object>((v) => v, onError: (Object e) => e);
        expect(first, isA<ApiError>());
        expect(paymentIntentIdOf(first as ApiError), pi);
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
        // One-shot: a later booking names the card again.
        AppScope.instance.ride
          ..rideId = null
          ..status = RideStatus.idle;
        FindingDriverController.active = null;
        await book(booking);
        expect(bodies.last['paymentMethodId'], 'pm_visa');
      },
    );
  });
}
