// PROMOTIONS price (contract 0.18.213): once the trip exists the discount
// is the trip's own Movera-paid `discount` fare line. The trip's fare stays
// the full fare; before boarding the rider is shown fare - discount.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

import 'promo_kit.dart';

Map<String, dynamic> _trip({List<Object?>? fareLines}) => {
  'tripId': 'trp_1',
  'status': 'requested',
  'version': 3,
  'categoryId': 'economy',
  'paymentMethod': 'cash',
  'pickup': {'address': 'Sergels torg 1', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Klockarvägen 37', 'lat': 59.2411, 'lng': 17.6031},
  'fare': {'amountMinor': promoFull, 'currency': 'SEK'},
  'fareLines': ?fareLines,
};

int _off(Map<String, dynamic> trip) =>
    TripDiscount.minorOf(trip, currency: 'SEK', fareMinor: promoFull);

void main() {
  test('the Movera-paid discount fare line is read (the extra `source` '
      'field changes nothing)', () {
    expect(_off(_trip(fareLines: [promoFareLine()])), promoOff);
    expect(
      _off(
        _trip(
          fareLines: [
            {
              'code': 'base',
              'amount': {'amountMinor': promoFull, 'currency': 'SEK'},
            },
            {
              'code': 'discount',
              'amount': {'amountMinor': -promoOff, 'currency': 'SEK'},
              'paidBy': 'movera',
            },
          ],
        ),
      ),
      promoOff,
    );
  });

  test('no discount: no fare lines, none of them a discount, a discount '
      'someone else pays, another currency, a malformed line', () {
    expect(_off(_trip()), 0);
    expect(_off(_trip(fareLines: const [])), 0);
    expect(
      _off(
        _trip(
          fareLines: [
            {
              'code': 'base',
              'amount': {'amountMinor': promoFull, 'currency': 'SEK'},
            },
          ],
        ),
      ),
      0,
    );
    expect(
      _off(
        _trip(
          fareLines: [
            {
              'code': 'discount',
              'amount': {'amountMinor': -promoOff, 'currency': 'SEK'},
              'paidBy': 'driver',
            },
            {
              'code': 'discount',
              'amount': {'amountMinor': -promoOff, 'currency': 'SEK'},
            },
          ],
        ),
      ),
      0,
    );
    expect(
      _off(
        _trip(
          fareLines: [
            {
              'code': 'discount',
              'amount': {'amountMinor': -promoOff, 'currency': 'EUR'},
              'paidBy': 'movera',
            },
            {'code': 'discount', 'paidBy': 'movera'},
            'discount',
            null,
          ],
        ),
      ),
      0,
    );
  });

  test('never more than the fare; what the rider pays is never below 0', () {
    expect(_off(_trip(fareLines: [promoFareLine(promoFull + 900)])), promoFull);
    expect(TripDiscount.payMajor(250, promoOff, 'SEK'), 200);
    expect(TripDiscount.payMajor(250, 0, 'SEK'), 250);
    expect(TripDiscount.payMajor(250, 99999, 'SEK'), 0);
    expect(TripDiscount.payMajor(79.3, 0, 'EUR'), 79.3);
  });

  test('a trip projection with the line: the fare stays full, the rider '
      'pays fare - discount', () {
    final snapshot = RideProjection.toSnapshot(
      _trip(fareLines: [promoFareLine()]),
    )!;
    expect(snapshot.price, 250);
    expect(snapshot.fare.amountMinor, promoFull);
    expect(snapshot.moveraDiscountMinor, promoOff);
    expect(snapshot.payPrice, 200);
    expect(snapshot.payFare.amountMinor, promoFull - promoOff);
  });

  test('a trip projection without the line is as before', () {
    final snapshot = RideProjection.toSnapshot(_trip())!;
    expect(snapshot.price, 250);
    expect(snapshot.moveraDiscountMinor, 0);
    expect(snapshot.payPrice, 250);
    expect(snapshot.payFare, snapshot.fare);
    expect(snapshot.toJson().containsKey('moveraDiscountMinor'), isFalse);
  });

  test('the saved ride keeps its discount over a save and a copy; a saved '
      'ride from before has none', () {
    final snapshot = RideProjection.toSnapshot(
      _trip(fareLines: [promoFareLine()]),
    )!;
    final read = RideSnapshot.fromJson(snapshot.toJson())!;
    expect(read.moveraDiscountMinor, promoOff);
    expect(read.payPrice, 200);
    // A status change keeps it; a new fare with its own discount sets it.
    expect(
      read.copyWith(status: RideStatus.driverAssigned).moveraDiscountMinor,
      promoOff,
    );
    final raised = read.copyWith(price: 270, moveraDiscountMinor: 5400);
    expect(raised.payPrice, 216);
    expect(read.copyWith(moveraDiscountMinor: 0).payPrice, 250);
    final old = RideSnapshot.fromJson(
      snapshot.toJson()..remove('moveraDiscountMinor'),
    )!;
    expect(old.moveraDiscountMinor, 0);
    expect(old.payPrice, 250);
  });
}
