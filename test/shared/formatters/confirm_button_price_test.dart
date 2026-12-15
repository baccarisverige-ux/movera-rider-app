import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// 793-PRICE (owner 2026-12-13, design A): the price on the confirm
/// sheet's button drops the decimals of a whole amount only; the app-wide
/// [formatMoney] keeps them (contract `moneyDisplay.wholeAmounts`).
void main() {
  test('a whole amount without decimals, per currency', () {
    expect(formatMoneyOnConfirmButton(const Money(23100)), '231 kr');
    expect(formatMoneyOnConfirmButton(const Money(123400)), '1 234 kr');
    expect(formatMoneyOnConfirmButton(const Money(800, 'EUR')), '8 €');
    expect(formatMoneyOnConfirmButton(const Money(5000, 'TND')), '5 DT');
    expect(formatMoneyOnConfirmButton(const Money(1250000, 'TND')), '1 250 DT');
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

  test('the app-wide format is unchanged', () {
    expect(formatMoney(const Money(23100)), '231,00 kr');
    expect(formatMoney(const Money(5000, 'TND')), '5.000 DT');
  });
}
