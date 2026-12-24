import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/review_changes.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/reservations/presentation/scheduled_ride_terms.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';

const _id = 'rsv_look';

ReservationDraft _draft(double price) => ReservationDraft(
  scheduledPickupAt: DateTime(2030, 9, 23, 6, 55),
  estimatedDropoffAt: DateTime(2030, 9, 23, 7, 26),
  pickup: const ReservationPlace(label: 'Storgatan 1', subtitle: 'Stockholm'),
  destination: const ReservationPlace(
    label: 'Arlanda Express',
    subtitle: 'Stockholm',
  ),
  categoryId: 'economy',
  categoryName: 'Movera',
  categoryImage: 'assets/images/rides/movera.webp',
  price: price,
  paymentMethod: 'Cash',
  note: 'Bags · Pet',
);

late ReservationController _rides;

/// One booked ride, made anew before each test.
Future<void> bookRide() async {
  _rides = ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(),
      nextId: () => _id,
    ),
    clock: () => DateTime(2030, 9, 1, 9),
  );
  await _rides.create(_draft(522));
}

/// The booked ride itself: its places have no points.
Reservation get bookedRide => _rides.byId(_id)!;

Widget _upcoming() =>
    UpcomingReservationPage(reservationId: _id, controller: _rides);

/// The four pages as they open.
final bookedPages = <String, Widget Function()>{
  'ride_scheduled': () =>
      RideScheduledPage(reservationId: _id, controller: _rides),
  'upcoming': _upcoming,
  'review_changes': () => ReviewChangesPage(
    original: _rides.byId(_id)!,
    draft: _draft(589),
    controller: _rides,
  ),
  'terms': () => ScheduledRideTermsPage(controller: _rides),
};

/// What the drawings do not show.
final otherBookedPages = <String, Widget Function()>{
  'upcoming_driver': _upcoming,
  'upcoming_below': _upcoming,
  'upcoming_end': _upcoming,
  'cancel_question': _upcoming,
  'scheduled_below': bookedPages['ride_scheduled']!,
};

Future<void> _scroll(WidgetTester tester, double by) =>
    tester.drag(find.byType(ListView).first, Offset(0, -by));

final bookedActs = <String, Future<void> Function(WidgetTester)>{
  'upcoming_driver': (tester) => _rides.applyDriverAssignment(
    _id,
    driver: const ReservationDriver(
      firstName: 'Elin',
      rating: 4.92,
      vehicle: 'Volvo V60',
      vehicleColor: 'White',
      plate: 'ABC 123',
    ),
  ),
  'upcoming_below': (tester) => _scroll(tester, 600),
  'upcoming_end': (tester) => _scroll(tester, 3000),
  'cancel_question': (tester) async {
    await _scroll(tester, 3000);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reservation-cancel')));
  },
  'scheduled_below': (tester) => _scroll(tester, 1500),
};
