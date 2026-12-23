import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';

/// Fable L 2026-12-23, two live payment faults in the ride's method
/// (ride_payment_method.dart), red on the real code first.
void main() {
  group('L-METHOD-CARD-EMPTY-ID', () {
    test('a cash ride + news "card" without an id: never "card:" with no '
        'id', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card'});
      expect(method.value, isNot('card:'));
      expect(method.value, 'cash', reason: 'no card to book with is known');
      expect(method.rebookBrand(null), 'cash');
    });

    test('the same from a whole projection (a read of the ride)', () {
      final method = RidePaymentMethod(label: 'Cash');
      expect(
        method.observeProjection({
          'projection': {'paymentMethod': 'card', 'paymentMethodId': ''},
        }),
        isFalse,
      );
      expect(method.value, 'cash');
    });

    test('a card with its id is still taken', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'});
      expect(method.value, 'card:pm_1');
    });
  });

  group('L-METHOD-NEWS-CASH', () {
    for (final (label, id) in const [
      ('Visa', 'card:pm_visa'),
      ('Apple Pay', 'apple'),
      ('Google Pay', 'google_pay'),
    ]) {
      test('a $label ride + news "cash" (no version): stays $id, never '
          'Pay in the car again', () {
        final method = RidePaymentMethod(label: label, id: id);
        method.observeLive({'paymentMethod': 'cash'});
        expect(method.value, id);
        expect(method.paidInCar, isFalse);
      });
    }

    test('a cash ride still takes the news "card" with its id', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'});
      expect(method.value, 'card:pm_1');
    });

    test('a card ride still takes another card or Apple Pay', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
      method.observeLive({'paymentMethod': 'apple_pay'});
      expect(method.value, 'apple');
      method.observeLive({'paymentMethod': 'card', 'paymentMethodId': 'pm_2'});
      expect(method.value, 'card:pm_2');
    });
  });

  group('L-METHOD-NEWS-CASH (H: older news by its version)', () {
    test('the method keeps the version it took: older news is refused', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
      method.observeLive({
        'paymentMethod': 'card',
        'paymentMethodId': 'pm_2',
        'version': 5,
      });
      expect(method.value, 'card:pm_2');
      method.observeLive({'paymentMethod': 'apple_pay', 'version': 4});
      expect(method.value, 'card:pm_2', reason: 'version 4 is older than 5');
      method.observeLive({'paymentMethod': 'apple_pay', 'version': 6});
      expect(method.value, 'apple');
    });

    test('a read of the ride with its version counts too', () {
      final method = RidePaymentMethod(label: 'Cash');
      method.observeProjection({
        'projection': {'paymentMethod': 'google_pay', 'version': 9},
      });
      expect(
        method.observeProjection({
          'projection': {'paymentMethod': 'apple_pay', 'version': 8},
        }),
        isFalse,
      );
      expect(method.value, 'google_pay');
    });

    testWidgets('the live feed keeps the version in ridePayment', (t) async {
      SharedPreferences.setMockInitialValues({});
      AppScope.instance.ride
        ..rideId = null
        ..status = RideStatus.idle
        ..authoritativeVersion = null;
      final rt = ApiRideRealtime(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'tripId': 'trp_v',
                'status': 'completed',
                'version': 12,
                'updatedAt': '2026-11-12T18:00:00Z',
                'paymentMethod': 'card',
                'paymentMethodId': 'pm_visa',
              }),
              200,
            ),
          ),
          env: AppEnv.current,
        ),
        pollInterval: const Duration(seconds: 2),
      );
      addTearDown(rt.dispose);
      final events = <RideRealtimeEvent>[];
      final sub = rt.subscribe('trp_v').listen(events.add);
      addTearDown(sub.cancel);
      await t.pump();
      await rt.reconnectAndResync('trp_v');
      await t.pump();
      final payment = events.lastWhere((e) => e.ridePayment != null);
      expect(payment.ridePayment!['version'], 12);
      expect(payment.ridePayment!['tripId'], 'trp_v');
      rt.dispose();
    });
  });

  group('L: the kept version belongs to one ride (Search again)', () {
    test('a new ride with a lower version is taken', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_1');
      method.observeProjection({
        'projection': {
          'tripId': 'trp_old',
          'paymentMethod': 'card',
          'paymentMethodId': 'pm_1',
          'version': 9,
        },
      });
      expect(
        method.observeProjection({
          'projection': {
            'tripId': 'trp_new',
            'paymentMethod': 'apple_pay',
            'version': 2,
          },
        }),
        isTrue,
        reason: 'version 2 of a NEW ride is not older than version 9',
      );
      expect(method.value, 'apple');
    });

    test('live news of the new ride after its first answer', () {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_1');
      method.observeLive({
        'tripId': 'trp_old',
        'paymentMethod': 'card',
        'paymentMethodId': 'pm_1',
        'version': 9,
      });
      method.observeLive({
        'tripId': 'trp_new',
        'paymentMethod': 'google_pay',
        'version': 1,
      });
      expect(method.value, 'google_pay');
      method.observeLive({
        'tripId': 'trp_new',
        'paymentMethod': 'apple_pay',
        'version': 0,
      });
      expect(method.value, 'google_pay', reason: 'older news of the new ride');
    });
  });
}
