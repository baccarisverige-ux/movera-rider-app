import 'package:movera_rider/features/reservations/domain/reservation.dart';

/// Book for later is switched off in this build (release until the server
/// reservation resource exists, ARCH-7 / contract C-8).
class ReservationsUnavailableException implements Exception {
  const ReservationsUnavailableException();

  @override
  String toString() =>
      'ReservationsUnavailableException(scheduling is not available)';
}

/// A scheduled ride needs the server's quote for its price (ARCH-16): the
/// rider is never booked at a catalog price the server did not quote.
class ScheduledQuoteRequiredException implements Exception {
  const ScheduledQuoteRequiredException(this.categoryId);

  final String categoryId;

  @override
  String toString() => 'ScheduledQuoteRequiredException($categoryId)';
}

/// Contract v0.18.17 Book later (`contract.json#bookLater.errors`): the
/// server refused a booked ride or a change for a rule of the zone. [limit]
/// is the zone's number in the server's answer (minutes or days).
class BookLaterRefusedException implements Exception {
  const BookLaterRefusedException(this.reason, {this.limit});

  /// `booking_too_soon`, `booking_too_far`, `trip_too_long`,
  /// `change_too_late`, `reservations_off` or `booked_rides_limit`.
  final String reason;
  final int? limit;

  static const reasons = {
    'booking_too_soon',
    'booking_too_far',
    'trip_too_long',
    'change_too_late',
    // Owner A (v0.18.19): Book later is off in this zone.
    'reservations_off',
    // B1.34 (v0.18.81, contract.json#bookLater.riderCap): the rider holds
    // the zone's maxOpenPerRider booked rides already (409, the number in
    // the server's message).
    'booked_rides_limit',
  };

  @override
  String toString() => 'BookLaterRefusedException($reason, $limit)';
}

/// The server says an earlier try is booked but refuses to show that ride: whether it still stands cannot be told.
class EarlierRideUnconfirmedException implements Exception {
  const EarlierRideUnconfirmedException();
}

/// The rider changed a later ride while the last try had no answer, and that
/// try turned out to be booked. The changed ride is not booked; [ride] is
/// the one the server has.
class EarlierRideBookedException implements Exception {
  const EarlierRideBookedException(this.ride);

  final Reservation ride;

  @override
  String toString() => 'EarlierRideBookedException(${ride.reservationId})';
}

/// v0.18.247 (contract.json#bookLater.sameBooked, L-LATER-DOUBLE): the
/// same later ride was booked again within 2 minutes; the server answered
/// 200 with [ride], the one already booked, and booked nothing new.
class SameRideBookedException implements Exception {
  const SameRideBookedException(this.ride, {this.hasTime = true});

  final Reservation ride;

  /// False when the answer had no pickup time (texts.lineNoTime).
  final bool hasTime;

  @override
  String toString() => 'SameRideBookedException(${ride.reservationId})';
}
