// Guest booking R1/R6: guestName is read back from every trip read the
// rider app makes (active trip, history, receipt) into memory only.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';

void main() {
  setUp(GuestNames.instance.clearForTest);

  Map<String, dynamic> projection(String id, {String? guestName}) => {
    'tripId': id,
    'kind': 'live',
    'status': 'searching',
    'version': 1,
    'categoryId': 'economy',
    'createdAt': '2026-12-06T10:00:00Z',
    'pickup': {'address': 'A', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'B', 'lat': 59.3143, 'lng': 18.0735},
    'stops': <Object>[],
    'paymentMethod': 'cash',
    if (guestName != null) 'guestName': guestName,
  };

  test('a trip projection (active trip, realtime) reads guestName', () {
    RideProjection.toSnapshot(projection('t1', guestName: 'Ali Omar'));
    RideProjection.toSnapshot(projection('t2'));
    expect(GuestNames.instance.of('t1'), 'Ali Omar');
    expect(GuestNames.instance.of('t2'), isNull);
  });

  test('the receipt reads guestName', () {
    ServerReceipt.tryParse({'tripId': 't3', 'guestName': 'Ali Omar'});
    expect(GuestNames.instance.of('t3'), 'Ali Omar');
  });
}
