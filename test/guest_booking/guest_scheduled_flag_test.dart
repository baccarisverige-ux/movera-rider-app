// Fable G1 (b), booked ride: with features.guestBooking off at send time a
// guest left in the draft is not sent (booked-ride draft and checkout).
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/scheduled_ride_checkout.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/application/scheduled_ride_booking.dart';
import 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';

import '../reservations/scheduled_quote_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 10, 21, 10);
  final wall = DateTime.utc(2026, 10, 22, 7, 15);
  const pickup = ReservationPlace(label: 'A', lat: 59.3293, lng: 18.0686);
  const destination = ReservationPlace(label: 'B', lat: 59.6497, lng: 17.9237);

  RideSelectionController picked() {
    final selection = RideSelectionController(
      bookingMode: BookingMode.scheduled,
    );
    addTearDown(selection.dispose);
    final ride = selection.rideById('economy');
    selection.selectRide(ride.id, ride.price);
    selection.scheduleFor(wall);
    adoptScheduledQuote(selection, 'economy');
    return selection;
  }

  setUp(() {
    GuestRiderDraft.instance.clear();
    GuestRiderDraft.instance.choose('Ali Omar');
  });
  tearDown(() {
    GuestRiderDraft.instance.clear();
    GuestRiderDraft.instance.featureOn = false;
  });

  for (final on in [false, true]) {
    test('flag ${on ? 'on' : 'off'}: booked ride guestName', () async {
      GuestRiderDraft.instance.featureOn = on;
      final expected = on ? 'Ali Omar' : null;
      final draft = ScheduledRideCheckout.draftFrom(
        selection: picked(),
        pickup: pickup,
        destination: destination,
      );
      expect(draft.guestName, expected);
      final reservations = _Capture(now);
      await ScheduledRideBooking.confirm(
        reservations: reservations,
        selection: picked(),
        pickup: pickup,
        destination: destination,
      );
      expect(reservations.sent!.guestName, expected);
    });
  }
}

class _Capture extends ReservationController {
  _Capture(DateTime now)
    : super(
        store: LocalReservationRepository(storage: MemoryReservationStorage()),
        clock: () => now,
      );

  ReservationDraft? sent;

  @override
  Future<Reservation> create(ReservationDraft draft) {
    sent = draft;
    return super.create(draft);
  }
}
