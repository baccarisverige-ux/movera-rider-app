import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';

/// Shared Book-later confirm path. SelectRide and tests use this so
/// scheduled mode never starts a live Finding Driver search.
class ScheduledRideBooking {
  static String ctaLabel(BookingMode mode, String categoryName) =>
      mode.ctaLabel(categoryName);

  /// ARCH-16: the price a scheduled ride is booked at is the server's
  /// current quote for [categoryId], never the catalog list price. Throws
  /// [ScheduledQuoteRequiredException] when the quote failed or expired, as
  /// Book now refuses to book without one.
  ///
  /// A quote binding the price for the scheduled time (contract C-8) is
  /// PROPOSED and needs backend agreement; until then the Book now quote
  /// taken at booking time is the authoritative figure.
  static double quotedPrice(
    RideSelectionController selection,
    String categoryId, {
    DateTime? now,
  }) {
    final price = selection.authoritativePriceFor(categoryId, now: now);
    if (price == null) throw ScheduledQuoteRequiredException(categoryId);
    return price;
  }

  /// rider-63: the pickup zone a Book-later time was picked in (Q9):
  /// [timeZone] when the caller knows it, else the zone of [pickup]'s
  /// point. Null only for a pickup with no point (a device-local booking).
  static String? pickupTimeZone(ReservationPlace pickup, {String? timeZone}) {
    if (timeZone != null) return timeZone;
    final lat = pickup.lat;
    final lng = pickup.lng;
    if (lat == null || lng == null) return null;
    return PickupSchedule.at(lat, lng).timeZone;
  }

  /// The instant of the wall-clock pick [wall] in [timeZone]; without a
  /// zone, [wall]'s fields in the device's time zone.
  static DateTime pickupInstant(DateTime wall, String? timeZone) =>
      timeZone == null
      ? DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute)
      : PickupSchedule(timeZone).toUtc(wall);

  static Future<Reservation> confirm({
    required ReservationController reservations,
    required RideSelectionController selection,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    String? note,
    String? parentReservationId,
    String? editingReservationId,
    double? price,
    String? timeZone,
    List<ReservationPlace> stops = const <ReservationPlace>[],
    bool priceAccepted = false,
    String? cardCheck,
    String? walletMethodId,
    Money? cardHoldShown,
    // v0.18.247 bookLater.sameBooked: one more car on purpose.
    bool anotherCar = false,
  }) {
    if (selection.entersFindingDriver || !selection.createsReservation) {
      throw StateError('scheduled booking cannot enter Finding Driver');
    }
    final picked = selection.scheduledFor;
    if (picked == null) {
      throw StateError('scheduled booking needs a pickup time');
    }
    // rider-63: the pick is the pickup zone's wall-clock time; the ride
    // keeps its instant and its zone.
    final zone = pickupTimeZone(pickup, timeZone: timeZone);
    final when = pickupInstant(picked, zone);
    final ride = selection.rideById(selection.selectedRideId);
    final payment = selection.selectedPaymentItem();
    if (payment == null) {
      throw StateError('scheduled booking needs an available payment method');
    }
    // route-eta-2026-12-01 (review round 2): the drop-off = pickup + the
    // server quote's trip time (was: + the pickup "N min" constant).
    // Review round 3: only from the server quote's trip time; none = no
    // drop-off is sent (never pickup + 0 or a constant).
    final tripMinutes = selection.authoritativeQuotes[ride.id]?.tripMinutes;
    final dropoff = tripMinutes == null
        ? null
        : when.add(Duration(minutes: tripMinutes));
    final quoted = quotedPrice(selection, ride.id);
    // A caller's price (the reviewed draft) must still be the quoted one.
    if (price != null &&
        selection.moneyOf(price) != selection.moneyOf(quoted)) {
      throw ScheduledQuoteRequiredException(ride.id);
    }
    final nextPrice = quoted;
    // v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
    // rider saw (the one [quoted] comes from).
    final agreedQuoteId = selection.quoteIdFor(ride.id);
    // PROMOTIONS price (0.18.213): the applied discount of that quote; the
    // price stays its full total.
    final discountMinor =
        selection.authoritativeQuotes[ride.id]?.appliedOffMinor ?? 0;
    if (editingReservationId != null) {
      return reservations.update(
        editingReservationId,
        ReservationPatch(
          scheduledPickupAt: when,
          estimatedDropoffAt: dropoff,
          pickup: pickup,
          destination: destination,
          categoryId: ride.id,
          categoryName: ride.name,
          categoryImage: ride.image,
          passengerCount: ride.seats,
          price: nextPrice,
          moveraDiscountMinor: discountMinor,
          currency: selection.currency,
          // On a server build the method changes at once through the
          // payment switch, never with the other changes (they have no
          // method on the server).
          paymentMethod: reservations.serverBacked ? null : payment.name,
          note: note,
          timeZone: zone,
          // rider-r4-28: the stops [quoted] priced.
          stops: stops,
          agreedQuoteId: agreedQuoteId,
          priceAccepted: priceAccepted,
        ),
      );
    }
    return reservations.create(
      ReservationDraft(
        scheduledPickupAt: when,
        estimatedDropoffAt: dropoff,
        pickup: pickup,
        destination: destination,
        categoryId: ride.id,
        categoryName: ride.name,
        categoryImage: ride.image,
        passengerCount: ride.seats,
        price: nextPrice,
        moveraDiscountMinor: discountMinor,
        currency: selection.currency,
        paymentMethod: payment.name,
        paymentBrand: payment.brand,
        cardCheck: cardCheck,
        walletMethodId: walletMethodId,
        cardHoldShown: cardHoldShown,
        note: note,
        parentReservationId: parentReservationId,
        timeZone: zone,
        stops: stops,
        walletFirst: selection.useWalletFirst,
        agreedQuoteId: agreedQuoteId,
        priceAccepted: priceAccepted,
        // v0.18.205 guest booking: this booking's guest only.
        guestName: GuestRiderDraft.instance.nameToSend,
        anotherCar: anotherCar,
      ),
    );
  }
}
