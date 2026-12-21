// W2 switch Layer 2: the booked-ride host (RidePaymentSwitch) from the Ride
// details Payment row while searching, with the driver on the way and in
// trip: tap Payment, pick, Confirm change; the PATCH goes out and the
// Payment row shows the new method. The openers in finding_drivers.dart /
// waiting_for_driver_details.dart are not this builder's files: this test
// wires the sheet the way they will.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_confirm_mode_test.dart' show sheetFor;
import '../payments/payment_screen_fakes.dart';

const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (phase, cancelLabel) in [
    ('searching', null),
    ('driver on the way', null),
    ('in trip', 'end'),
  ]) {
    testWidgets('$phase: Payment -> card -> Confirm change; the row shows it', (
      tester,
    ) async {
      final bodies = <Object?>[];
      final api = ApiClient(
        env: _live,
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body));
          return http.Response(
            jsonEncode({'tripId': 'trp_1', 'version': 3}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final method = ValueNotifier<String>('cash');
      late PaymentScreenController controller;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => RideDetailsSheet.open(
                  context,
                  pickupAddress: 'A',
                  destinationAddress: 'B',
                  rideType: 'Movera',
                  price: 179,
                  paymentMethod: 'cash',
                  notes: RideNotes.empty,
                  cancelLabel: cancelLabel,
                  onCancelTrip: (_) {},
                  paymentListenable: method,
                  onChangePayment: (sheet) async {
                    controller = sheetFor(method.value, FakeDefaults());
                    final brand = await RidePaymentSwitch.open(
                      sheet,
                      tripId: 'trp_1',
                      current: method.value,
                      methods: () => const RideMethods(selectable: []),
                      controller: controller,
                      switcher: PaymentSwitchController(api: api),
                    );
                    if (brand != null) method.value = brand;
                  },
                ),
                child: const Text('details'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('details'));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('ride-details-payment'));
      final before = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(bodies, [
        {'paymentMethod': 'card', 'paymentMethodId': 'pm_visa'},
      ]);
      expect(method.value, 'card:pm_visa');
      expect(find.byKey(const ValueKey('payment-screen-page')), findsNothing);
      final after = tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      expect(after, isNot(before));
    });
  }
}
