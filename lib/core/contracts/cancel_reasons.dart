/// Cancel reason codes (`contract.json#cancelReasons`, v0.3.0), sent as
/// `reasonCode`. The server validates them per actor; the Rider only ever
/// sends [rider] codes.
abstract final class CancelReasonCodes {
  static const rider = <String>[
    'pickup_incorrect',
    'wrong_ride_option',
    'requested_by_mistake',
    'wait_too_long',
    'destination_change',
    'driver_not_suitable',
    'plans_changed',
    'something_else',
  ];

  /// Codes other actors use; the Rider reads them on a cancelled trip
  /// (`cancellation.reasonCode`) and never sends them.
  static const noShow = <String>['rider_no_show'];
  static const admin = <String>[
    'admin_safety',
    'admin_fraud',
    'admin_rider_request',
    'admin_driver_request',
    'admin_operational',
    'admin_other',
  ];
  static const system = <String>[
    'system_no_driver',
    'system_payment_failed',
    'system_zone_closed',
    'system_error',
    // v0.18.246: a booked ride cancelled because the rider is still blocked
    // at its search time (riderModeration.limitedSession.bookedRide).
    'system_rider_blocked',
  ];

  static bool isRiderCode(Object? raw) => raw is String && rider.contains(raw);

  /// The code a rider cancel names when the rider has picked no reason
  /// (cancel-first: the why-sheet comes after the cancel, or a booking
  /// stand-down). openapi `CancelCommand` requires `reasonCode`, and a
  /// server that follows it refuses a cancel without one (rider-u19).
  static const unspecified = 'something_else';

  /// The reason part of a rider cancel body: contract `reasonCode` (the
  /// registry code, else [unspecified]), plus the pre-v0.3 `reason` key the
  /// stand-in server and older backends read (compatibility, one release).
  static Map<String, Object> riderCancelBody(String? reason) => {
    'reasonCode': isRiderCode(reason) ? reason! : unspecified,
    if (reason != null) 'reason': reason,
  };

  /// Body of `POST /trips/{tripId}/cancel-reason` (contract v0.4.4, owner
  /// decision 6): the reason a rider picks after a cancel-first. A legacy
  /// id that is not a registry code is kept as the `note`.
  static Map<String, Object> riderReasonBody(String reason) => {
    'reasonCode': isRiderCode(reason) ? reason : unspecified,
    if (!isRiderCode(reason)) 'note': reason,
  };
}
