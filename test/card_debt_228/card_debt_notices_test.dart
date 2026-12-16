import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';

/// P3 step 8 point 6 (contract v0.18.228 debtWallet.notices; server deepLink
/// movera-rider://wallet): the five card debt notice kinds open the Wallet,
/// never a ride, even with a tripId; other kinds route as before.
void main() {
  const kinds = [
    'card_debt_paid',
    'card_debt_paid_by_credit',
    'card_debt_try_failed',
    'card_debt_try_stopped',
    'card_debt_try_needs_you',
  ];

  test('each card debt kind opens the Wallet', () {
    for (final kind in kinds) {
      final p = PushPayload.fromMap({
        'kind': kind,
        'deepLink': 'movera-rider://wallet',
        'tripId': 'trp_1',
        'notificationId': 'n1',
      });
      expect(p.destination, PushDestination.wallet, reason: kind);
      expect(p.routedRideId, isNull, reason: kind);
      expect(p.opensWallet, isTrue, reason: kind);
    }
  });

  test(
    'the wallet link alone opens the Wallet; unknown kinds stay the Notifications list',
    () {
      expect(
        PushPayload.fromMap({
          'kind': 'something_new',
          'deepLink': 'movera-rider://wallet',
        }).destination,
        PushDestination.wallet,
      );
      expect(
        PushPayload.fromMap({'kind': 'something_new'}).destination,
        PushDestination.notifications,
      );
      expect(
        PushPayload.fromMap({
          'kind': 'refund',
          'deepLink': 'movera://trips/trp_1/receipt',
        }).destination,
        PushDestination.refund,
      );
    },
  );

  test('the bell list uses the same rule (a row without a push payload)', () {
    expect(PushPayload.opensWalletFor('card_debt_try_failed', null), isTrue);
    expect(
      PushPayload.opensWalletFor('other', 'movera-rider://wallet'),
      isTrue,
    );
    expect(PushPayload.opensWalletFor('other', 'movera://trips/x'), isFalse);
  });
}
