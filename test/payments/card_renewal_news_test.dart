// Decision 122 (contract 0.18.252 cardPayments.renewalRefused.payInCar):
// the SERVER may change a booked card ride to pay in the car
// (cardRenewal.state moved_to_pay_in_car). That change reaches the
// screen at once; the rider's own news "cash" on a card ride stays
// refused (L-METHOD-NEWS-CASH).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the server moved the card ride to pay in the car: taken', () {
    final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
    method.observeLive({
      'paymentMethod': 'cash',
      'cardRenewal': {
        'state': 'moved_to_pay_in_car',
        'payInCarAt': '2026-12-24T08:00:00Z',
      },
    });
    expect(method.value, 'cash');
    expect(method.paidInCar, isTrue);
  });

  test('news "cash" without that state stays refused on a card ride', () {
    for (final renewal in [
      null,
      {'state': 'refused', 'payInCarAt': '2026-12-24T08:00:00Z'},
      {'state': 'confirm_needed', 'payInCarAt': '2026-12-24T08:00:00Z'},
    ]) {
      final method = RidePaymentMethod(label: 'Visa', id: 'card:pm_visa');
      method.observeLive({'paymentMethod': 'cash', 'cardRenewal': ?renewal});
      expect(method.value, 'card:pm_visa', reason: '$renewal');
    }
  });

  testWidgets('the live feed carries cardRenewal with the payment', (t) async {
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
              'tripId': 'trp_r',
              'status': 'completed',
              'version': 7,
              'updatedAt': '2026-11-12T18:00:00Z',
              'paymentMethod': 'cash',
              'cardRenewal': {
                'state': 'moved_to_pay_in_car',
                'payInCarAt': '2026-12-24T08:00:00Z',
              },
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
    final sub = rt.subscribe('trp_r').listen(events.add);
    addTearDown(sub.cancel);
    await t.pump();
    await rt.reconnectAndResync('trp_r');
    await t.pump();
    final payment = events.lastWhere((e) => e.ridePayment != null);
    expect(
      (payment.ridePayment!['cardRenewal'] as Map?)?['state'],
      'moved_to_pay_in_car',
    );
    rt.dispose();
  });
}
