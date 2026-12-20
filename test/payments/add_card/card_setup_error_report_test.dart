import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';

/// L-RIDER-CARD-COULDNOTSTART: a non-Stripe error (a Klarna enum
/// ArgumentError) must still end as CardSetupCouldNotStart, but is no longer
/// swallowed: only its runtime type reaches the crash reporter.
void main() {
  test(
    'ArgumentError -> CouldNotStart and only its type is reported',
    () async {
      final reported = <Object>[];
      const secret = 'seti_123_secret_abc pk_test_xyz 4242424242424242';
      final result = await guardCardSetupStep(
        () async => throw ArgumentError(secret),
        report: reported.add,
      );

      expect(result, isA<CardSetupCouldNotStart>());
      expect(reported, [ArgumentError]);
      expect(reported.single.toString(), isNot(contains('secret')));
    },
  );

  test('the recorded error carries the type name only', () {
    const error = CardSetupUnexpectedError(ArgumentError);
    expect(error.toString(), 'CardSetupUnexpectedError(ArgumentError)');
  });

  test('a normal result passes through and reports nothing', () async {
    final reported = <Object>[];
    final result = await guardCardSetupStep(
      () async => const CardSetupCancelled(),
      report: reported.add,
    );
    expect(result, isA<CardSetupCancelled>());
    expect(reported, isEmpty);
  });
}
