// L-PAID-IN-CAR-BY-NAME (rest): the booked ride's payment mark was chosen
// from the shown name in English words ("cash", "pay in car"), so a Swedish
// "Betala i bilen" or French "Payer à bord" ride showed the wallet picture
// instead of the pay-in-car mark. It is chosen from the method itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';

void main() {
  Future<void> mark(WidgetTester t, String method, {String? brand}) =>
      t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReservationPaymentMark(method: method, brand: brand),
          ),
        ),
      );

  for (final name in ['Pay in car', 'Betala i bilen', 'Payer à bord']) {
    testWidgets('"$name" shows the pay-in-car mark', (t) async {
      await mark(t, name);
      expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  }

  // With the method itself the name does not count at all.
  for (final (name, brand, inCar) in [
    ('Betala i bilen', 'cash', true),
    ('Kort •••• 4242', 'card:pm_1', false),
    ('Apple Pay', 'apple', false),
  ]) {
    testWidgets('"$name" ($brand): ${inCar ? 'pay in car' : 'a card'}', (
      t,
    ) async {
      await mark(t, name, brand: brand);
      expect(
        find.byIcon(Icons.payments_outlined),
        inCar ? findsOneWidget : findsNothing,
      );
      expect(
        find.byIcon(Icons.credit_card_rounded),
        inCar ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('Google Pay keeps the wallet picture, as by name before', (
    t,
  ) async {
    await mark(t, 'Google Pay', brand: 'google_pay');
    expect(find.byIcon(Icons.credit_card_rounded), findsNothing);
    expect(find.byIcon(Icons.payments_outlined), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}
