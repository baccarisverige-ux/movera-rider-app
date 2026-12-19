part of 'in_process_mock_client.dart';

/// Mock-up (a) Layer 1: `PATCH /trips/{id}` with `paymentMethod` alone
/// (no route, pickup or offer field) is a switch of the ride's payment
/// method (contract `cardPayments.switchMethod`; server
/// `src/payments/switchMethod.ts`).
bool _isPaymentSwitch(Map<String, dynamic> body) =>
    body.containsKey('paymentMethod') &&
    body['routeChange'] != true &&
    !body.containsKey('pickup') &&
    !body.containsKey('pickupAddress') &&
    !body.containsKey('destinationAddress') &&
    !body.containsKey('offerIncrease') &&
    !body.containsKey('offerIncreaseKr');

const _cardMethods = {'card', 'apple_pay', 'google_pay'};

/// Demo card ids that answer like the server would (tests, the QA page).
const mockDeclinedCardId = 'card_mock_declined';
const mockBankCheckCardId = 'card_mock_3ds';

/// How many times the ride may switch to a card method (`switchLimit`).
const _maxSwitches = 3;

/// The answer to a switch: (HTTP status, payload). Every refusal leaves
/// the ride's method as it was.
(int, Map<String, dynamic>) _paymentSwitch(
  Map<String, dynamic> ride,
  Map<String, dynamic> body,
  String requestId,
) {
  final wanted = body['paymentMethod']?.toString() ?? '';
  final wantedId = body['paymentMethodId']?.toString();
  final current = ride['paymentMethod']?.toString() ?? 'cash';
  if (wanted == current && wantedId == ride['paymentMethodId']) {
    return (200, {'code': 'OK', 'ride': ride, 'projection': ride});
  }
  if (_statusOf(ride).isTerminal) {
    return (
      409,
      _error(
        'invalid_transition',
        requestId,
        reason: 'trip_ended',
        message: 'This ride has ended.',
        projection: ride,
      ),
    );
  }
  if (wanted == 'cash') {
    if (_cardMethods.contains(current)) {
      return (
        400,
        _error('invalid_request', requestId, reason: 'payment_method_locked'),
      );
    }
    ride['paymentMethod'] = 'cash';
    ride.remove('paymentMethodId');
    _touch(ride);
    return (200, {'code': 'OK', 'ride': ride, 'projection': ride});
  }
  if (!_cardMethods.contains(wanted)) {
    return (
      400,
      _error(
        'invalid_request',
        requestId,
        reason: 'payment_method_not_available',
      ),
    );
  }
  final switches = (ride['paymentSwitches'] as num?)?.toInt() ?? 0;
  if (switches >= _maxSwitches) {
    return (409, _error('conflict', requestId, reason: 'payment_switch_limit'));
  }
  if (wantedId == mockDeclinedCardId) {
    return (402, _error('conflict', requestId, reason: 'payment_declined'));
  }
  if (wantedId == mockBankCheckCardId) {
    return (
      402,
      {
        ..._error('conflict', requestId, reason: 'payment_action_required'),
        'details': ['paymentIntentId=pi_mock_3ds'],
      },
    );
  }
  ride['paymentMethod'] = wanted;
  if (wantedId != null) ride['paymentMethodId'] = wantedId;
  ride['paymentSwitches'] = switches + 1;
  _touch(ride);
  return (200, {'code': 'OK', 'ride': ride, 'projection': ride});
}
