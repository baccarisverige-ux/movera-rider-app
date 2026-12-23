import 'package:movera_rider/core/contracts/wire_time.dart';

/// Decision 122 (contract 0.18.252 `cardPayments.renewalRefused.state`):
/// `TripProjection.cardRenewal` of a booked card ride whose new hold before
/// pickup was refused. Absent while the ride's hold is fine.
class CardRenewal {
  const CardRenewal({required this.state, this.payInCarAt});

  /// The bank refused the new hold: another card, else pay in the car.
  static const refused = 'refused';

  /// The bank wants the rider to confirm the card.
  static const confirmNeeded = 'confirm_needed';

  /// The server changed the ride to pay in the car, same price.
  static const movedToPayInCar = 'moved_to_pay_in_car';

  static const _states = {refused, confirmNeeded, movedToPayInCar};

  final String state;

  /// The pickup time less 2 hours: after it, without a hold, the ride is
  /// paid in the car.
  final DateTime? payInCarAt;

  /// Null for anything the contract does not name.
  static CardRenewal? fromWire(Object? raw) {
    if (raw is! Map) return null;
    final state = raw['state'];
    if (state is! String || !_states.contains(state)) return null;
    return CardRenewal(
      state: state,
      payInCarAt: WireTime.tryParse(raw['payInCarAt']),
    );
  }

  Map<String, Object?> toJson() => {
    'state': state,
    if (payInCarAt != null) 'payInCarAt': payInCarAt!.toUtc().toIso8601String(),
  };
}
