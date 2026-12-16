import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// 793-PRICE (owner 2026-12-13, design A; contract
/// `moneyDisplay.confirmButton`, movera-contracts #252): the price on the
/// confirm sheet's button drops the decimals of a whole SEK or EUR amount
/// only; dinars keep theirs, and the app-wide [formatMoney] keeps them
/// (`moneyDisplay.wholeAmounts`).
void main() {
  test('a whole SEK or EUR amount without decimals', () {
    expect(formatMoneyOnConfirmButton(const Money(23100)), '231 kr');
    expect(formatMoneyOnConfirmButton(const Money(123400)), '1 234 kr');
    expect(formatMoneyOnConfirmButton(const Money(800, 'EUR')), '8 €');
  });

  test('dinars keep their three decimals, also when whole', () {
    expect(formatMoneyOnConfirmButton(const Money(5000, 'TND')), '5.000 DT');
    expect(
      formatMoneyOnConfirmButton(const Money(1250000, 'TND')),
      '1 250.000 DT',
    );
  });

  test('any other amount exactly as formatMoney', () {
    for (final money in const [
      Money(23150),
      Money(123450),
      Money(741, 'EUR'),
      Money(5250, 'TND'),
      Money(1, 'SEK'),
    ]) {
      expect(formatMoneyOnConfirmButton(money), formatMoney(money));
    }
    expect(formatMoneyOnConfirmButton(const Money(123450)), '1 234,50 kr');
  });

  // movera-contracts #252 fixtures/money_confirm_button.json, place
  // confirmButton (head 2874e10), and the same amounts in categoryRow /
  // receipt / push, which keep their decimals.
  const fixtures = <(int, String, String, String)>[
    (23100, 'SEK', '231 kr', '231,00 kr'),
    (3500, 'SEK', '35 kr', '35,00 kr'),
    (12675, 'SEK', '126,75 kr', '126,75 kr'),
    (123450, 'SEK', '1 234,50 kr', '1 234,50 kr'),
    (123400, 'SEK', '1 234 kr', '1 234,00 kr'),
    (100000, 'SEK', '1 000 kr', '1 000,00 kr'),
    (12345600, 'SEK', '123 456 kr', '123 456,00 kr'),
    (100, 'SEK', '1 kr', '1,00 kr'),
    (1, 'SEK', '0,01 kr', '0,01 kr'),
    (800, 'EUR', '8 €', '8,00 €'),
    (741, 'EUR', '7,41 €', '7,41 €'),
    (2500, 'EUR', '25 €', '25,00 €'),
    (250000, 'EUR', '2 500 €', '2 500,00 €'),
    (123456, 'EUR', '1 234,56 €', '1 234,56 €'),
    (5000, 'TND', '5.000 DT', '5.000 DT'),
    (12350, 'TND', '12.350 DT', '12.350 DT'),
    (1250000, 'TND', '1 250.000 DT', '1 250.000 DT'),
  ];
  for (final (minor, currency, button, elsewhere) in fixtures) {
    test('contract fixture $minor $currency: "$button" on the button, '
        '"$elsewhere" elsewhere', () {
      final money = Money(minor, currency);
      expect(formatMoneyOnConfirmButton(money), button);
      expect(formatMoney(money), elsewhere);
    });
  }

  test('the app-wide format is unchanged', () {
    expect(formatMoney(const Money(23100)), '231,00 kr');
    expect(formatMoney(const Money(5000, 'TND')), '5.000 DT');
  });
}
