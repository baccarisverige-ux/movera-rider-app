import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';

/// Session G, job G3 (leading session 2026-12-22 18:55): the payment card
/// branch is joined for its names and texts only. Klarna, Revolut Pay and
/// Link reach the server and come back from it EXACTLY as on main today:
/// the branch's `wirePayment` ("card") and its later-ride read of
/// `appPaymentMethod` are not in. They come later with step K5b.
void main() {
  const methods = {
    'klarna': 'Klarna',
    'revolut_pay': 'Revolut Pay',
    'link': 'Link',
  };

  for (final MapEntry(key: brand, value: name) in methods.entries) {
    test('$brand: a later ride is priced with "$brand", never "card"', () {
      final body = ApiReservationRepository.scheduledQuoteBody(
        categoryId: 'economy',
        at: DateTime.utc(2027, 1, 5, 9),
        pickup: const ReservationPlace(label: 'A', lat: 59.33, lng: 18.06),
        destination: const ReservationPlace(label: 'B', lat: 59.31, lng: 18.07),
        stops: const [],
        paymentBrand: brand,
      );
      expect(body['paymentMethod'], brand);
      expect(contractPaymentMethodOf(brand), brand);
    });

    test('$brand: a booked trip from the server reads as today', () {
      final r = ApiReservationRepository.reservationOfTrip({
        'tripId': 'trip-g3',
        'status': 'scheduled',
        'scheduledAt': '2027-01-05T09:00:00Z',
        'paymentMethod': brand,
      });
      expect(r.paymentBrand, brand);
      expect(r.paymentMethod, name);
    });

    test('$brand: "card" plus appPaymentMethod reads as main reads it', () {
      // Main already reads it through RidePaymentMethod.brandOf.
      final r = ApiReservationRepository.reservationOfTrip({
        'tripId': 'trip-g3',
        'status': 'scheduled',
        'scheduledAt': '2027-01-05T09:00:00Z',
        'paymentMethod': 'card',
        'appPaymentMethod': brand,
      });
      expect(r.paymentBrand, brand);
      expect(r.paymentMethod, name);
    });
  }
}
