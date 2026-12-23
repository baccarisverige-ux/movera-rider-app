import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/ride_selection/application/payment_refusal.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';

/// L-PAY-REFUSAL-WORDS: the booking refusals say what really happened.
/// - A card removed on another phone (400 card_not_found) is said plainly,
///   the saved cards are read again and the payment choice opens; Pay in
///   car is not chosen for the rider (the zone may not offer it).
/// - "Coming soon" never tells the rider to choose Pay in car where the
///   zone does not offer it.
void main() {
  for (final lang in ['en', 'sv', 'fr']) {
    final l10n = lookupAppLocalizations(Locale(lang));

    test('$lang: a card removed on another phone', () {
      const reason = 'card_not_found';
      expect(PaymentRefusal.opensPaymentChoice(reason), isTrue);
      expect(PaymentRefusal.choosesPayInCar(reason), isFalse);
      expect(PaymentRefusal.readsCardsAgain(reason), isTrue);
      final text = PaymentRefusal.text(l10n, reason, payInCarOffered: true);
      expect(text, l10n.paymentCardRemoved);
      expect(text, isNot(l10n.paymentMethodNotAvailable));
    });

    test('$lang: "coming soon" names Pay in car only where offered', () {
      const reason = 'payment_method_coming_soon';
      expect(
        PaymentRefusal.text(l10n, reason, payInCarOffered: true),
        l10n.paymentMethodComingSoon,
      );
      final without = PaymentRefusal.text(l10n, reason, payInCarOffered: false);
      expect(without, l10n.paymentMethodComingSoonOther);
      expect(without, isNot(contains(l10n.payCash)));
    });

    test('$lang: the other reasons keep their words', () {
      for (final offered in [true, false]) {
        expect(
          PaymentRefusal.text(
            l10n,
            'payment_method_off',
            payInCarOffered: offered,
          ),
          l10n.paymentMethodOff,
        );
        expect(
          PaymentRefusal.text(
            l10n,
            'payment_method_not_available',
            payInCarOffered: offered,
          ),
          l10n.paymentMethodNotAvailable,
        );
      }
      expect(PaymentRefusal.readsCardsAgain('payment_method_off'), isFalse);
    });
  }
}
