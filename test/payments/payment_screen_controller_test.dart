import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

import 'payment_screen_fakes.dart';

/// Payment screens D-2 (Fable plan GO 2026-12-17): the state behind the ONE
/// Payment methods body (pictures 1a/1b/1i/2i/1l/2l, 3a/3b/3c/4a/Ac/Ad).
List<String> kinds(PaymentScreenController c) => [
  for (final r in c.rows) '${r.kind.name}${r.expired ? ':expired' : ''}',
];

void main() {
  test(
    'iOS: Apple Pay, Pay in car, the saved cards (never Google Pay)',
    () async {
      final h = Harness();
      await h.controller.load();
      expect(kinds(h.controller), ['applePay', 'cash', 'card', 'card:expired']);
    },
  );

  test('Android: Google Pay, never Apple Pay', () async {
    final h = Harness(platform: TargetPlatform.android);
    await h.controller.load();
    expect(kinds(h.controller), ['googlePay', 'cash', 'card', 'card:expired']);
  });

  test(
    'card OFF in the zone (production today): no card rows, no error',
    () async {
      final h = Harness(offer: const {'cash': 'available'});
      await h.controller.load();
      expect(kinds(h.controller), ['cash']);
      expect(h.controller.saveFailed, isFalse);
    },
  );

  test('coming soon is listed greyed and never selectable', () async {
    final h = Harness(
      offer: const {'cash': 'available', 'apple_pay': 'coming_soon'},
    );
    await h.controller.load();
    final apple = h.controller.rows.first;
    expect(apple.kind, PaymentRowKind.applePay);
    expect(apple.comingSoon, isTrue);
    await h.controller.select(apple);
    expect(h.server.saves, isEmpty);
  });

  test('the selected row is the profile\'s default', () async {
    final h = Harness(
      defaults: const ProfilePaymentDefaults(
        personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
      ),
    );
    await h.controller.load();
    expect(h.controller.selectedRow!.card, visa);
  });

  test(
    'a tap selects and saves the default for the current profile; then the "Saved as your default" line',
    () async {
      final h = Harness();
      await h.controller.load();
      expect(h.controller.savedFor, isNull);
      final card = h.controller.rows.firstWhere((r) => r.card == visa);
      await h.controller.select(card);
      expect(h.server.saves, ['personal card:pm_visa']);
      expect(h.controller.isSelected(card), isTrue);
      expect(h.controller.savedFor, RideProfileKind.personal);
    },
  );

  test(
    'a failed save: selection goes back, no line, failure flagged',
    () async {
      final h = Harness();
      h.server.saveError = const ApiError(code: 'unavailable', message: 'down');
      await h.controller.load();
      final before = h.controller.selected;
      final card = h.controller.rows.firstWhere((r) => r.card == visa);
      await h.controller.select(card);
      expect(h.controller.selected, before);
      expect(h.controller.savedFor, isNull);
      expect(h.controller.saveFailed, isTrue);
    },
  );

  test('an expired card is never selectable', () async {
    final h = Harness();
    await h.controller.load();
    final old = h.controller.rows.firstWhere((r) => r.expired);
    await h.controller.select(old);
    expect(h.server.saves, isEmpty);
  });

  test(
    'Switch: the shared Personal/Business choice is saved, the line goes, the other profile\'s default is read',
    () async {
      final h = Harness(
        defaults: const ProfilePaymentDefaults(
          personal: PaymentDefault(method: 'cash'),
          business: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
        ),
      );
      await h.controller.load();
      await h.controller.select(h.controller.rows.first);
      expect(h.controller.savedFor, RideProfileKind.personal);
      await h.controller.switchProfile();
      expect(h.businessSaves, [true]);
      expect(h.controller.business, isTrue);
      expect(h.controller.savedFor, isNull);
      expect(h.controller.selectedRow!.card, visa);
    },
  );

  test(
    'Business profile off (FLOW-11): always Personal, Switch does nothing',
    () async {
      final h = Harness(businessAllowed: false, business: true);
      await h.controller.load();
      expect(h.controller.business, isFalse);
      expect(h.controller.profile, RideProfileKind.personal);
      await h.controller.switchProfile();
      expect(h.businessSaves, isEmpty);
    },
  );

  test(
    'the balance is read through the one getter, as given (no math)',
    () async {
      final h = Harness(balance: const Money(12000));
      await h.controller.load();
      expect(h.controller.balance, const Money(12000));
      h.balance = const Money(-3500);
      await h.controller.switchProfile();
      expect(h.controller.balance, const Money(-3500));
    },
  );
}
