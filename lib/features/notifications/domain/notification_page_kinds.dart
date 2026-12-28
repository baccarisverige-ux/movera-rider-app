/// Which notices never stand on the Notification page (owner 2026-12-25:
/// no ride status there; messages from support, money, account and receipts
/// stay). The server hides the same kinds. The one list here, for the server's rows and for the pushes kept on the phone.
/// The phone's own notices and the ride messages in the app do not read it.
///
/// Whole names on purpose: a kind this app does not know stays visible.
abstract final class NotificationPageKinds {
  static const Set<String> hidden = {
    // The moments of a ride (contract `riderTripPush`).
    'trip_update',
    'ride_check',
    'call_ringing',
    // Driver chat: it lives in the chat only (v0.18.5 chat.appStorage).
    'trip_message',
    // Booked rides: those of `bookLater.push.kinds` a rider gets.
    'reservation_reminder',
    'reservation_driver_found',
    'reservation_no_driver',
    'reservation_no_driver_found',
    'reservation_rider_blocked',
  };

  /// The older ride pushes, 'ride.driver_arrived' and the like.
  static const List<String> _olderRidePushes = ['ride.', 'trip.'];

  static bool shows(String kind) =>
      !hidden.contains(kind) && !_olderRidePushes.any(kind.startsWith);
}
