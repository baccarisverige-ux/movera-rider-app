import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/booking/application/booking_attempt.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// W2 (contract.json#walletSheet): an Apple Pay / Google Pay booking names
/// the sheet's pm_ as paymentMethodId on every POST of its flow; the repeat
/// after a bank check names the checked pi_; other methods never carry it.
class _NoActive implements ActiveTripRepository {
  @override
  Future<RideSnapshot?> fetchActive() async => null;
}

const _pi = 'pi_3WalletIntent';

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

  group('contractTripBody', () {
    Map<String, dynamic> body(String method, {String? pm, String? check}) =>
        BookingCoordinator.contractTripBody(
          quoteId: 'q-body',
          categoryId: 'standard',
          paymentMethod: method,
          cardCheck: check,
          walletPaymentMethodId: pm,
          pickupLat: 59.3,
          pickupLng: 18.0,
          destinationLat: 59.6,
          destinationLng: 17.9,
        );

    test('Apple Pay / Google Pay: the sheet pm_ is paymentMethodId', () {
      expect(body('apple', pm: 'pm_a')['paymentMethod'], 'apple_pay');
      expect(body('apple', pm: 'pm_a')['paymentMethodId'], 'pm_a');
      expect(body('google_pay', pm: 'pm_g')['paymentMethod'], 'google_pay');
      expect(body('google_pay', pm: 'pm_g')['paymentMethodId'], 'pm_g');
    });

    test('the bank-check repeat names the pi_', () {
      expect(body('apple', pm: 'pm_a', check: _pi)['paymentMethodId'], _pi);
    });

    test('pay in car never carries a wallet pm_', () {
      expect(body('cash', pm: 'pm_a').containsKey('paymentMethodId'), false);
      expect(body('apple').containsKey('paymentMethodId'), false);
    });
  });

  group('BookingCoordinator flow', () {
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
          if (step == 'net') throw http.ClientException('offline');
          if (step == '402') {
            return http.Response(
              jsonEncode({
                'code': 'conflict',
                'message': 'm',
                'reason': 'payment_action_required',
                'details': ['paymentIntentId:$_pi'],
              }),
              402,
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

    Future<String> book(BookingCoordinator b, {String method = 'apple'}) =>
        b.submitFinding(
          pickupAddress: 'A',
          destinationAddress: 'B',
          pickupLat: 59.3293,
          pickupLng: 18.0686,
          destinationLat: 59.34,
          destinationLng: 18.07,
          rideType: 'standard',
          price: 120,
          paymentMethod: method,
          quoteId: 'q1',
          quoteSignedPayload: 'sig',
          quoteExpiresAt: DateTime.now().add(const Duration(minutes: 5)),
          quoteTotalMinor: 12000,
        );

    test('the pm_ goes with the POST; 402 → bank check → ONE repeat with '
        'the pi_ and a new key', () async {
      final (booking, bodies, keys) = wire(['402']);
      booking.useWalletPaymentMethod('apple_pay', 'pm_sheet');
      expect(booking.holdsWalletPaymentMethod, isTrue);
      await expectLater(book(booking), throwsA(isA<ApiError>()));
      booking.useCardCheck(_pi);
      expect(await book(booking), 'r2');
      expect(bodies[0]['paymentMethod'], 'apple_pay');
      expect(bodies[0]['paymentMethodId'], 'pm_sheet');
      expect(bodies[1]['paymentMethodId'], _pi);
      expect(keys[1], isNot(keys[0]));
      expect(bodies[0].containsKey('walletAgreement'), isFalse);
    });

    test(
      'a pm_ for Apple Pay never rides with Google Pay or pay in car',
      () async {
        final (booking, bodies, _) = wire([]);
        booking.useWalletPaymentMethod('apple_pay', 'pm_sheet');
        await book(booking, method: 'google_pay');
        expect(bodies.single.containsKey('paymentMethodId'), isFalse);
      },
    );

    test('second tap after an unanswered POST: no second sheet, same pm_, '
        'same Idempotency-Key', () async {
      // The first POST, its one resend and the active-trip read all fail.
      final (booking, bodies, keys) = wire(['net', 'net']);
      booking.useWalletPaymentMethod('apple_pay', 'pm_sheet');
      await expectLater(book(booking), throwsA(anything));
      // The next tap starts a booking flow: the pm_ stays (no new sheet).
      booking.clearCardCheck();
      expect(booking.holdsWalletPaymentMethod, isTrue);
      expect(await book(booking), isNotEmpty);
      expect(bodies.last['paymentMethodId'], 'pm_sheet');
      expect(keys.toSet(), hasLength(1), reason: 'one Idempotency-Key');
    });

    test('pickup-circle repeat keeps the pm_; a refused booking forgets it '
        'on the next flow', () async {
      final (booking, _, _) = wire(['402']);
      booking.useWalletPaymentMethod('apple_pay', 'pm_sheet');
      await expectLater(book(booking), throwsA(isA<ApiError>()));
      booking.clearCardCheckKeepingWalletPaymentMethod();
      expect(booking.holdsWalletPaymentMethod, isTrue);
      booking.clearCardCheck();
      expect(booking.holdsWalletPaymentMethod, isFalse);
    });

    group('Fable M1: a kept pm_ is reused only for the same booking', () {
      const price = Money(25900, 'SEK');
      test('unanswered, then the same price: reused (no new sheet)', () async {
        final (booking, _, _) = wire(['net', 'net']);
        booking.useWalletSheetPaymentMethod('apple_pay', 'pm_sheet', price);
        await expectLater(book(booking), throwsA(anything));
        booking.clearCardCheck();
        expect(booking.walletPaymentMethodFits('apple_pay', price), isTrue);
      });

      test('unanswered, then another price or currency: a new sheet', () async {
        final (booking, _, _) = wire(['net', 'net']);
        booking.useWalletSheetPaymentMethod('apple_pay', 'pm_sheet', price);
        await expectLater(book(booking), throwsA(anything));
        booking.clearCardCheck();
        expect(
          booking.walletPaymentMethodFits(
            'apple_pay',
            const Money(26900, 'SEK'),
          ),
          isFalse,
        );
        expect(
          booking.walletPaymentMethodFits(
            'apple_pay',
            const Money(25900, 'EUR'),
          ),
          isFalse,
        );
        expect(booking.walletPaymentMethodFits('google_pay', price), isFalse);
      });

      test('unanswered, then 5+ minutes: a new sheet', () async {
        final (booking, _, _) = wire(['net', 'net']);
        var now = DateTime(2026, 12, 20, 10);
        booking.cardCheckClock = () => now;
        booking.useWalletSheetPaymentMethod('apple_pay', 'pm_sheet', price);
        await expectLater(book(booking), throwsA(anything));
        booking.clearCardCheck();
        now = now.add(BookingAttempt.reuseWindow);
        expect(booking.walletPaymentMethodFits('apple_pay', price), isFalse);
      });

      test('the data wipe forgets the pm_ even while unanswered', () async {
        final booking = AppScope.instance.booking;
        booking.useWalletSheetPaymentMethod('apple_pay', 'pm_sheet', price);
        booking.forgetWalletPaymentMethod();
        expect(booking.holdsWalletPaymentMethod, isFalse);
        booking.useWalletSheetPaymentMethod('apple_pay', 'pm_sheet', price);
        UserDataWipe.resetInMemory();
        expect(AppScope.instance.booking.holdsWalletPaymentMethod, isFalse);
      });
    });

    test('clearCardCheck forgets the pm_', () {
      final (booking, _, _) = wire([]);
      booking.useWalletPaymentMethod('google_pay', 'pm_g');
      booking.clearCardCheck();
      expect(booking.holdsWalletPaymentMethod, isFalse);
    });
  });
}
