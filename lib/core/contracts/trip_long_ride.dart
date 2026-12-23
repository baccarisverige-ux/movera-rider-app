import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';

/// The payload key of [TripLongRide] on a realtime event.
const String longRideKey = 'longRide';

/// Contract v0.18.236 `TripProjection.longRide` (plan job 21): the ride gets
/// much longer than booked and the server asks the rider: a price up to
/// [maxPrice], go on at [agreedPrice], or end the ride. Both prices are the
/// server's; the app works out nothing. It is there only while the zone's
/// mode is on and only once asked; a [state] the app does not know is
/// shown as nothing.
class TripLongRide {
  const TripLongRide({
    required this.askId,
    required this.state,
    required this.agreedPrice,
    required this.maxPrice,
    this.askedAt,
    this.reasons = const {},
  });

  static const String open = 'open';
  static const String accepted = 'accepted';
  static const String continued = 'continued';
  static const String declined = 'declined';
  static const String ended = 'ended';
  static const String closed = 'closed';
  static const states = {open, accepted, continued, declined, ended, closed};

  static TripLongRide? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['askId'];
    final state = raw['state'];
    final agreed = Money.fromWire(raw['agreedPrice']);
    final max = Money.fromWire(raw['maxPrice']);
    if (id is! String || id.isEmpty || !states.contains(state)) return null;
    if (agreed == null || max == null || agreed.currency != max.currency) {
      return null;
    }
    final reasons = raw['reasons'];
    return TripLongRide(
      askId: id,
      state: state as String,
      agreedPrice: agreed,
      maxPrice: max,
      askedAt: WireTime.tryParse(raw['askedAt']),
      reasons: {
        if (reasons is List)
          for (final reason in reasons)
            if (reason is String) reason,
      },
    );
  }

  final String askId;
  final String state;
  final Money agreedPrice;
  final Money maxPrice;
  final DateTime? askedAt;

  /// `minutes`, `percent` (both time) and `km`: they pick the words.
  final Set<String> reasons;

  bool get isOpen => state == open;
  bool get byTime => reasons.contains('minutes') || reasons.contains('percent');
  bool get byDistance => reasons.contains('km');
}
