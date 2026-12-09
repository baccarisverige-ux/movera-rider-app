// NEW-CATEGORIES (plan/NEWCAT-STEPS-S1.md G): the upgrade offer names a
// new category by words, never by its raw key.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/l10n/l10n.dart';

void main() {
  test('new rows and unknown keys read as words', () {
    L10n.use('en');
    expect(upgradeCategoryName('premium_electric'), 'Premium electric');
    expect(upgradeCategoryName('women_for_women'), 'Women for women');
    expect(upgradeCategoryName('courier'), 'Courier');
    expect(upgradeCategoryName('transport'), 'Transport');
    expect(upgradeCategoryName('wheelchair'), L10n.current.categoryWheelchair);
    expect(upgradeCategoryName('brand_new_row'), 'Brand new row');
    expect(upgradeCategoryName('economy'), 'Movera');
  });
}
