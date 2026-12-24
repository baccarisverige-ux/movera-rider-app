import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';

/// L-CONFIRM-CARD-BUTTON, part 1: the bell row of the push "Confirm your
/// card" (server src/payments/rideCard.ts:624, kind card_confirm_needed,
/// deep link movera-rider://trips/{tripId}, no tripId in the row) opens its
/// ride, as the tapped push already does (PushPayload.routedRideId).
void main() {
  test('the contract trip links of a bell row name the ride', () {
    for (final link in [
      'movera-rider://trips/trp_1',
      'movera://trips/trp_1',
      'movera://ride/trp_1',
    ]) {
      expect(
        notificationRideTarget(rideId: null, deepLink: link),
        'trp_1',
        reason: link,
      );
    }
  });

  test('the row\'s own ride id still wins', () {
    expect(
      notificationRideTarget(
        rideId: 'trp_2',
        deepLink: 'movera-rider://trips/trp_1',
      ),
      'trp_2',
    );
  });

  test('links that are no ride open nothing', () {
    for (final link in [
      'movera-rider://wallet',
      'movera://support/tck_1',
      'https://trips/trp_1',
      'movera-rider://trips/',
      'movera-rider://trips/trp_1/receipt',
      '',
    ]) {
      expect(
        notificationRideTarget(rideId: null, deepLink: link),
        isNull,
        reason: link,
      );
    }
  });

  // Main reads the trip link itself (11e0877f0), no kind needed.
  test('card_confirm_needed\'s link opens its trip', () {
    expect(
      notificationRideTarget(
        rideId: null,
        deepLink: 'movera-rider://trips/trp_1',
      ),
      'trp_1',
    );
  });
}
