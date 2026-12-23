// Payment screens D-6 (picture Bs): the sheet's right inset moved from the
// sheet onto its rows so the hairlines reach the right edge. The hold line
// (P1's set_pickup_card_hold.dart, untouched) and Confirm must sit exactly
// where they sat on main for a card ride: same x, same width, the hold line
// directly above Confirm. The numbers below were measured on main a1b1414
// with this same test.
//
// Owner 2026-12-23 (decisions 131 and 182): the hold line is off this
// screen. Confirm keeps its place on the sheet the airport has.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

void main() {
  setUp(() {
    L10n.use('en');
    SetPickupPage.spotLook = false;
  });
  tearDown(() => SetPickupPage.spotLook = true);

  for (final (width, height) in [(390.0, 844.0), (320.0, 568.0)]) {
    testWidgets('card ride at $width pt: no hold line, Confirm keeps '
        'its place (x 20, width ${width - 40})', (tester) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: SetPickupPage(
            initialPosition: const LatLng(59.3326, 18.0649),
            initialAddress: 'Drottninggatan 1',
            destinationAddress: 'Odenplan',
            destinationPosition: const LatLng(59.3429, 18.0496),
            ride: const SetPickupRide(
              name: 'Movera',
              image: 'missing.png',
              seats: 4,
              etaMin: 5,
              tripMinutes: 12,
            ),
            fare: SetPickupFare(
              totalKr: 200,
              cardHold: const Money(24000, 'SEK'),
            ),
            payment: const SetPickupPayment(
              brand: 'card:demo-visa-4242',
              name: 'Visa •••• 4242',
              detail: '',
            ),
            brandMark: (_) => const SizedBox(),
            geocoding: _SilentGeocoder(),
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CardHoldNotice), findsNothing);
      final confirm = tester.getRect(
        find.byKey(const ValueKey('set-pickup-confirm')),
      );
      expect(confirm.left, 20);
      expect(confirm.width, width - 40);
    });
  }
}
