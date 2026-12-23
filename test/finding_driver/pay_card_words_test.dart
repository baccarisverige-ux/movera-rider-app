import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/pay_card_words.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// M33 step 1 (proof only, no lib/): the payment card of a ride that
/// started as paid in the car. A method name that is empty or only spaces
/// is no known method: the "Pay in the car" card must stay. Today it shows
/// an empty title and "You pay in the app. Nothing to pay in the car." (a
/// false sentence while the ride is still paid in the car): red until the
/// RED step 2.
///
/// Can the name be empty? Yes: a ride booked with the label "" and no id
/// keeps "" as its value (ride_payment_method.dart:75-80), and
/// SearchPaymentName.name returns paymentLabelFor("") (search_payment_name
/// .dart:88), which gives the label back unchanged (payment_labels.dart:42).
/// Whether a booking can carry "" is not read here.
void main() {
  const sheet = SearchingSheetSettings();
  final payInCar = sheet.shown.singleWhere((c) => c.id == 'payment');

  SearchingCardSettings payCard(String? method) => rideCards(
    sheet,
    withPayCard: true,
    method: method,
    l10n: L10n.current,
  ).singleWhere((c) => c.id == 'payment');

  test('no method (null): the Pay in the car card', () {
    expect(payCard(null), same(payInCar));
  });

  test('"Apple Pay": its name, nothing to pay in the car', () {
    final card = payCard('Apple Pay');
    expect(card.title['en'], 'Apple Pay');
    expect(card.text['en'], L10n.current.payCardInApp);
  });

  for (final empty in const ['', ' ', '   ']) {
    test('the name "$empty" is not known: the Pay in the car card stays', () {
      final card = payCard(empty);
      expect(card.title['en'], 'Pay in the car', reason: 'title');
      expect(card.text['en'], isNot(L10n.current.payCardInApp));
      expect(card, same(payInCar));
    });
  }

  test('without the Pay in the car card at the start, nothing is added', () {
    for (final method in const [null, '', 'Apple Pay']) {
      final cards = rideCards(
        sheet,
        withPayCard: false,
        method: method,
        l10n: L10n.current,
      );
      expect(cards.where((c) => c.id == 'payment'), isEmpty);
    }
  });
}
