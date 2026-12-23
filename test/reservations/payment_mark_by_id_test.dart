// L-PAID-IN-CAR-BY-NAME (rest): the booked ride's payment mark was chosen
// from the shown name in English words ("cash", "pay in car"), so a Swedish
// "Betala i bilen" or French "Payer à bord" ride showed the wallet picture
// instead of the pay-in-car mark. It is chosen from the method itself.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';

void main() {
  Future<void> mark(WidgetTester t, String method) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(body: ReservationPaymentMark(method: method)),
    ),
  );

  for (final name in ['Pay in car', 'Betala i bilen', 'Payer à bord']) {
    testWidgets('"$name" shows the pay-in-car mark', (t) async {
      await mark(t, name);
      expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  }
}
