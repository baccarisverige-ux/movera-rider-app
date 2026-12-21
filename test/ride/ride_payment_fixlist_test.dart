// Fable fix list on #831 (W2 switch openers): M1 the new method goes to
// the ride session and the saved ride (Search again / Try again book with
// it) and a restored ride's method is a brand, never a bare pm_ id; M2 every
// reader takes the one RidePaymentMethod; S1/S2 the trip zone's methods,
// no Apple Pay / Google Pay on the web; S3 the wallet sheet asks the price
// less the balance part; S4 ended rides and an unreadable method.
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
  });

  test('S3: the wallet sheet amount is the price less the balance part', () {
    expect(
      walletRest(const Money(17900, 'SEK'), 5000),
      const Money(12900, 'SEK'),
    );
    expect(walletRest(const Money(1000, 'SEK'), 5000), const Money(0, 'SEK'));
    expect(walletRest(const Money(1000, 'SEK'), 0), const Money(1000, 'SEK'));
  });

  group('N1: which brand Try again / Search again use', () {
    test('after a switch the new brand; a label falls back', () {
      final m = RidePaymentMethod(label: 'Cash', id: 'cash');
      expect(m.rebookBrand('cash'), 'cash');
      m.observeProjection({'paymentMethod': 'card', 'paymentMethodId': 'pm_2'});
      expect(m.rebookBrand('cash'), 'card:pm_2');
      final label = RidePaymentMethod(label: 'Visa •••• 4242');
      expect(label.rebookBrand('card:pm_7'), 'card:pm_7');
      expect(label.rebookBrand(null), isNull);
    });

    test('back on Finding after Waiting switched: adopts the session / saved '
        'brand, Try again books it, _payInCar is off', () {
      final session = RideSession()..rideId = 'trp_1';
      final finding = RidePaymentMethod(label: 'Cash', id: 'cash');
      // Waiting switched cash -> Apple Pay (M1 wrote it to the session).
      final waiting = RidePaymentMethod(
        label: 'Cash',
        id: 'cash',
        onChange: (b) => session.bookedPaymentMethodId = b,
      );
      waiting.observeProjection({'paymentMethod': 'apple_pay'});
      expect(session.bookedPaymentMethodId, 'apple');
      // Finding resumes (_resumeFindingAfterDriverCancel).
      finding.adopt(session.bookedPaymentMethodId);
      finding.adopt(null);
      expect(finding.value, 'apple');
      expect(finding.value == 'cash', isFalse);
      expect(finding.rebookBrand('cash'), 'apple');
      // A saved ride with a label only changes nothing.
      finding.adopt('Visa •••• 4242');
      expect(finding.value, 'apple');
      // The saved ride's brand wins when the session has none.
      final other = RidePaymentMethod(label: 'Cash');
      other.adopt(null);
      other.adopt('card:pm_3');
      expect(other.rebookBrand('cash'), 'card:pm_3');
    });

    test('the saved ride holds the old brand, the session the new one: '
        'rebook uses the new one (resume order: saved, then session)', () {
      final session = RideSession()
        ..rideId = 'trp_1'
        ..bookedPaymentMethodId = 'card:pm_new';
      const savedOld = 'cash';
      final finding = RidePaymentMethod(label: 'Cash', id: 'cash');
      finding.adopt(savedOld);
      finding.adopt(session.bookedPaymentMethodId);
      expect(finding.rebookBrand(savedOld), 'card:pm_new');
    });
  });
}
