// L-PAID-IN-CAR-BY-NAME (rest): the booked ride's payment mark was chosen
// from the shown name in English words ("cash", "pay in car"), so a Swedish
// "Betala i bilen" or French "Payer à bord" ride showed the wallet picture
// instead of the pay-in-car mark. It is chosen from the method itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

void main() {
  Finder drawing(String asset) =>
      find.byWidgetPredicate((w) => w is RiderIconSpot && w.asset == asset);
  final cash = drawing(RiderSticker.cash.asset);
  final card = drawing(RiderDrawing.cardFront.asset);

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
      expect(cash, findsOneWidget);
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
      expect(cash, inCar ? findsOneWidget : findsNothing);
      expect(card, inCar ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('Google Pay keeps the wallet drawing, as by name before', (
    t,
  ) async {
    await mark(t, 'Google Pay', brand: 'google_pay');
    expect(card, findsNothing);
    expect(cash, findsNothing);
    expect(drawing(RiderSticker.wallet.asset), findsOneWidget);
  });
}
