import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-12-22: "it must show the same selected payment method". Every
/// place between booking and receipt names the ride's method through these
/// few ways; each one here is read as the screens read it.
const _visa = 'card:demo-visa-4242';

Map<String, dynamic> _trip(Map<String, dynamic> pay) => {
  'tripId': 'trp_1',
  'id': 'trp_1',
  'status': 'completed',
  'version': 3,
  'pickup': {'address': 'Pickup 1', 'lat': 59.33, 'lng': 18.06},
  'dropoff': {'address': 'Destination 2', 'lat': 59.31, 'lng': 18.07},
  'categoryId': 'economy',
  'scheduledAt': '2026-12-21T10:00:00Z',
  'updatedAt': '2026-12-21T10:00:00Z',
  'fare': {'amountMinor': 15000, 'currency': 'SEK'},
  ...pay,
};

const _wire = [
  ('Apple Pay', {'paymentMethod': 'apple_pay'}),
  ('Google Pay', {'paymentMethod': 'google_pay'}),
  ('Card', {'paymentMethod': 'card', 'paymentMethodId': 'pm_unknown'}),
  ('Klarna', {'paymentMethod': 'card', 'appPaymentMethod': 'klarna'}),
  ('Pay in car', {'paymentMethod': 'cash'}),
];

RideSnapshot _open(Map<String, dynamic> pay) =>
    RideProjection.toSnapshot(_trip({...pay, 'status': 'accepted'}))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => L10n.use('en'));

  group('the app is opened again during the ride', () {
    for (final (name, pay) in _wire) {
      test('$name: search, on the way, on trip, Ride details', () {
        final ride = _open(pay);
        final method = RidePaymentMethod(
          label: ride.paymentMethod,
          id: ride.paymentMethodId,
        );
        addTearDown(method.dispose);
        expect(paymentLabelFor(method.label), name);
      });
    }
  });

  group('booked and past rides from the server', () {
    for (final (name, pay) in _wire) {
      test('$name: Activity and the details page', () {
        final ride = ApiReservationRepository.reservationOfTrip(_trip(pay));
        expect(paymentLabelFor(ride.paymentMethod), name);
        expect(TripText.payment(null, ride), name);
      });
    }
  });

  group('changed to a saved card during the ride', () {
    setUp(() => AppScope.instance.savedCards.load());

    test('the screens name the card', () {
      final method = RidePaymentMethod(label: 'Cash', id: 'cash');
      addTearDown(method.dispose);
      method.value = _visa;
      expect(paymentLabelFor(method.label), 'Visa •••• 4242');
      expect(paymentLabelFor(method.labels.value), 'Visa •••• 4242');
    });

    test('also when the app is opened again', () {
      final method = RidePaymentMethod(label: 'Card', id: _visa);
      addTearDown(method.dispose);
      expect(paymentLabelFor(method.label), 'Visa •••• 4242');
    });

    test('the finished ride and Activity name the card', () async {
      RideSnapshot? saved;
      await rememberRidePayment(
        _visa,
        session: RideSession()..rideId = 'trp_1',
        read: () async => _open({'paymentMethod': 'cash'}),
        save: (s) async => saved = s,
      );
      expect(paymentLabelFor(saved!.paymentMethod), 'Visa •••• 4242');
    });
  });

  for (final (stored, name) in [('apple', 'Apple Pay'), ('Card', 'Kort')]) {
    testWidgets('Change route, the payment step: $stored reads $name', (
      tester,
    ) async {
      L10n.use('sv');
      addTearDown(() => L10n.use('en'));
      await tester.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            locale: const Locale('sv'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => RouteChangeSheet.confirm(
                  context,
                  quote: RouteChangeQuote(
                    pickupAddress: 'Pickup 1',
                    pickupPoint: const GeoPoint(59.33, 18.06),
                    destinationAddress: 'Destination 2',
                    destinationPoint: const GeoPoint(59.31, 18.07),
                    stops: const [],
                    oldPriceKr: 300,
                    newPriceKr: 250,
                  ),
                  paymentMethod: stored,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('route-change-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('route-change-pay')), findsOneWidget);
      expect(find.text(stored), findsNothing);
      // The ride's row and the refund choice.
      expect(find.text(name), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('refund-to-original')));
      await tester.pumpAndSettle();
      expect(find.textContaining(stored), findsNothing);
      expect(find.text(L10n.current.confirmRefundTo(name)), findsOneWidget);
    });
  }
}
