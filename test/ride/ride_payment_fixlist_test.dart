// Fable fix list on #831 (W2 switch openers): M1 the new method goes to
// the ride session and the saved ride (Search again / Try again book with
// it) and a restored ride's method is a brand, never a bare pm_ id; M2 every
// reader takes the one RidePaymentMethod; S1/S2 the trip zone's methods,
// no Apple Pay / Google Pay on the web; S3 the wallet sheet asks the price
// less the balance part; S4 ended rides and an unreadable method.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';

import '../payments/payment_screen_fakes.dart';

Map<String, dynamic> _trip(Map<String, Object?> pay) => {
  'tripId': 'trp_1',
  'status': 'searching',
  'version': 3,
  'categoryId': 'economy',
  'fare': {'amountMinor': 21700, 'currency': 'SEK'},
  'pickup': {'address': 'A', 'lat': 59.33, 'lng': 18.06},
  'dropoff': {'address': 'B', 'lat': 59.31, 'lng': 18.07},
  ...pay,
};

void main() {
  group('M1', () {
    test('a new brand goes to the session and the saved ride', () async {
      final session = RideSession()..rideId = 'trp_1';
      RideSnapshot? saved = RideProjection.toSnapshot(
        _trip({'paymentMethod': 'cash'}),
      );
      final method = RidePaymentMethod(
        label: 'Cash',
        id: 'cash',
        onChange: (brand) => rememberRidePayment(
          brand,
          session: session,
          read: () async => saved,
          save: (s) async => saved = s,
        ),
      );
      method.observeProjection({
        'paymentMethod': 'card',
        'paymentMethodId': 'pm_9',
      });
      await Future<void>.delayed(Duration.zero);
      expect(session.bookedPaymentMethodId, 'card:pm_9');
      expect(saved!.paymentMethodId, 'card:pm_9');
      expect(saved!.paymentMethod, 'Card');
      method.value = 'apple';
      await Future<void>.delayed(Duration.zero);
      expect(session.bookedPaymentMethodId, 'apple');
      expect(saved!.paymentMethod, 'Apple Pay');
    });

    test('another ride\'s saved snapshot is left alone; a label is never '
        'written as a brand', () async {
      final session = RideSession()..rideId = 'trp_other';
      final snap = RideProjection.toSnapshot(_trip({'paymentMethod': 'cash'}));
      RideSnapshot? written;
      final method = RidePaymentMethod(
        label: 'Cash',
        onChange: (brand) => rememberRidePayment(
          brand,
          session: session,
          read: () async => snap,
          save: (s) async => written = s,
        ),
      );
      method.value = 'google_pay';
      await Future<void>.delayed(Duration.zero);
      expect(session.bookedPaymentMethodId, 'google_pay');
      expect(written, isNull);
      session.bookedPaymentMethodId = null;
      method.value = 'Visa •••• 4242';
      expect(session.bookedPaymentMethodId, isNull);
    });

    test('a restored ride\'s method is the app brand, never pm_…', () {
      RideSnapshot r(Map<String, Object?> p) =>
          RideProjection.toSnapshot(_trip(p))!;
      final card = r({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'});
      expect(card.paymentMethodId, 'card:pm_1');
      expect(card.paymentMethod, isNot(contains('pm_')));
      expect(r({'paymentMethod': 'apple_pay'}).paymentMethodId, 'apple');
      expect(r({'paymentMethod': 'google_pay'}).paymentMethodId, 'google_pay');
      expect(r({'paymentMethod': 'cash'}).paymentMethodId, 'cash');
      expect(r({'paymentMethodId': 'cash'}).paymentMethodId, 'cash');
      expect(
        r({
          'paymentMethod': 'card',
          'appPaymentMethod': 'klarna',
        }).paymentMethodId,
        'klarna',
      );
    });

    test('Search again / Try again read the one method', () {
      final stages = File(
        'lib/features/active_ride/presentation/waiting_for_driver_stages.dart',
      ).readAsStringSync();
      expect(stages, contains('_payment.isBrand\n        ? _payment.value'));
      final rebook = File(
        'lib/features/finding_driver/presentation/finding_drivers_rebook.dart',
      ).readAsStringSync();
      expect(rebook, contains('paymentMethod: _payment.isBrand'));
      expect(rebook, contains('paymentMethodLabel: _payment.label'));
    });
  });

  test('M2: no reader of the booked ride takes the old widget method', () {
    for (final path in [
      'lib/features/active_ride/presentation/waiting_for_driver_changes.dart',
      'lib/features/active_ride/presentation/waiting_for_driver_research.dart',
      'lib/features/active_ride/presentation/waiting_for_driver_stages.dart',
      'lib/features/active_ride/presentation/waiting_for_driver_details.dart',
      'lib/features/active_ride/presentation/waiting_for_driver_sheet.dart',
      'lib/features/finding_driver/presentation/finding_drivers_pickup_edit.dart',
      'lib/features/finding_driver/presentation/finding_drivers_upgrade_cancel.dart',
      'lib/features/finding_driver/presentation/finding_drivers_rebook.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src, isNot(contains('widget.paymentMethod')), reason: path);
    }
    final finding = File(
      'lib/features/finding_driver/presentation/finding_drivers.dart',
    ).readAsStringSync();
    // Only the RidePaymentMethod's own start reads the widget's method.
    expect('widget.paymentMethod,'.allMatchesIn(finding), 1);
    expect(finding, contains('final ride = _ownedRide;'));
  });

  test('M2: the route change sheet reads the current brand (cash -> card '
      'is not cash)', () {
    final method = RidePaymentMethod(label: 'Cash');
    final snap = RideProjection.toSnapshot(
      _trip({'paymentMethod': 'cash'}),
    )!.copyWith(paymentMethod: method.label, paymentMethodId: method.value);
    expect(snap.paymentMethodId, 'cash');
    method.value = 'card:pm_1';
    final after = snap.copyWith(
      paymentMethod: method.label,
      paymentMethodId: method.value,
    );
    expect(after.paymentMethodId, 'card:pm_1');
  });

  group('S1 / S2', () {
    test('web: never Apple Pay or Google Pay', () async {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        final m = await bookedRideMethods(
          current: 'cash',
          offer: (_) async => MethodOffer.available,
          cards: () async => const [visa],
          walletReady: (_) async => true,
          platform: platform,
          web: true,
        );
        expect(m.selectable, ['cash', 'card:pm_visa']);
      }
    });

    test('a phone without a usable wallet (no key): no wallet row', () async {
      final asked = <String>[];
      final m = await bookedRideMethods(
        current: 'cash',
        offer: (_) async => MethodOffer.available,
        cards: () async => const [],
        walletReady: (method) async {
          asked.add(method);
          return false;
        },
        platform: TargetPlatform.iOS,
        web: false,
      );
      expect(asked, ['apple_pay']);
      expect(m.selectable, ['cash']);
    });

    test('the app wiring reads the trip pickup zone, not the rider zone', () {
      final src = File(
        'lib/features/payments/application/ride_payment_switch_wiring.dart',
      ).readAsStringSync();
      expect(src, contains('riderConfig.forPickup(pickupLat, pickupLng)'));
      expect(src, isNot(contains('currentRiderZone(')));
      expect(src, contains('platformPayAvailableWithKey(key)'));
    });
  });

  test('S3: the wallet sheet amount is the price less the balance part', () {
    expect(
      walletRest(const Money(17900, 'SEK'), 5000),
      const Money(12900, 'SEK'),
    );
    expect(walletRest(const Money(1000, 'SEK'), 5000), const Money(0, 'SEK'));
    expect(walletRest(const Money(1000, 'SEK'), 0), const Money(1000, 'SEK'));
  });

  test('S4: the hosts stop on ended rides and searches', () {
    final details = File(
      'lib/features/active_ride/presentation/waiting_for_driver_details.dart',
    ).readAsStringSync();
    expect(details, contains('_tracking.status.isCompletedSurface'));
    expect(details, contains('onChangePayment: _rideOver'));
    final finding = File(
      'lib/features/finding_driver/presentation/finding_drivers.dart',
    ).readAsStringSync();
    expect(finding, contains('_terminalPending != null'));
    expect(finding, contains('onChangePayment: _searchEnded'));
    // The switch loads deferred from both openers.
    expect(finding, contains('deferred as pay_switch'));
    expect(
      File(
        'lib/features/active_ride/presentation/waiting_for_driver.dart',
      ).readAsStringSync(),
      contains('deferred as pay_switch'),
    );
  });
}

extension on String {
  int allMatchesIn(String s) =>
      RegExp(RegExp.escape(this)).allMatches(s).length;
}
