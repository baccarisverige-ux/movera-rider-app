import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/pickup_edit_card.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable research M1 (contract.json#cardPayments.holdShown): the line "We
/// reserve {amount} on your card. You pay only the final price." stands
/// directly above the confirm button on Set pickup (booking), on the route
/// change confirm (an added stop) and on the pickup move while searching,
/// when the rider pays by card / Apple Pay / Google Pay and the server sent
/// a cardHold. Never for cash, never without a cardHold.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => L10n.use('en'));

  const hold = Money(23050, 'SEK');
  final line = find.byKey(const ValueKey('card-hold-shown'));
  String text(Money amount) => L10n.current.cardHoldShown(formatMoney(amount));

  /// [above] ends at or above where [below] starts, with nothing between.
  void directlyAbove(WidgetTester tester, Finder above, Finder below) {
    final a = tester.getRect(above);
    final b = tester.getRect(below);
    expect(a.bottom, lessThanOrEqualTo(b.top));
    expect(b.top - a.bottom, lessThan(24));
  }

  group('Set pickup (booking)', () {
    Future<void> pump(
      WidgetTester tester, {
      required String brand,
      Money? cardHold,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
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
            fare: SetPickupFare(totalKr: 200, cardHold: cardHold),
            payment: SetPickupPayment(
              brand: brand,
              name: brand == 'cash' ? 'Cash' : 'Visa •••• 4242',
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
    }

    for (final brand in ['card:demo-visa-4242', 'apple', 'google_pay']) {
      testWidgets('$brand: the hold, directly above Confirm', (tester) async {
        await pump(tester, brand: brand, cardHold: hold);
        expect(line, findsOneWidget);
        expect(find.text(text(hold)), findsOneWidget);
        directlyAbove(
          tester,
          line,
          find.byKey(const ValueKey('set-pickup-confirm')),
        );
      });
    }

    testWidgets('cash: no hold line, even with a cardHold', (tester) async {
      await pump(tester, brand: 'cash', cardHold: hold);
      expect(line, findsNothing);
    });

    testWidgets('card without a cardHold (card payments off): none', (
      tester,
    ) async {
      await pump(tester, brand: 'card:demo-visa-4242');
      expect(line, findsNothing);
    });

    testWidgets('in Swedish and French, the contract\'s words', (tester) async {
      for (final lang in ['sv', 'fr']) {
        L10n.use(lang);
        await pump(tester, brand: 'card:demo-visa-4242', cardHold: hold);
        expect(find.text(text(hold)), findsOneWidget, reason: lang);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('route change confirm (an added stop)', () {
    RouteChangeQuote quote({Money? cardHold}) => RouteChangeQuote(
      pickupAddress: 'Sergels torg',
      pickupPoint: const GeoPoint(59.3326, 18.0649),
      destinationAddress: 'Odenplan',
      destinationPoint: const GeoPoint(59.3429, 18.0496),
      stops: const [],
      oldPriceKr: 190,
      newPriceKr: 230,
      differenceMinor: 4000,
      newTotalMinor: 23000,
      routeQuoteId: 'rq_1',
      cardHold: cardHold,
    );

    Future<void> pump(
      WidgetTester tester,
      RouteChangeQuote quote, {
      required String method,
      String? methodId,
    }) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RouteChangeSheet(
                quote: quote,
                paymentMethod: method,
                paymentMethodId: methodId,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('card ride with an extra hold: shown above Confirm, and '
        'above the payment step\'s Confirm', (tester) async {
      const extra = Money(4600, 'SEK');
      await pump(
        tester,
        quote(cardHold: extra),
        method: 'Visa •••• 4242',
        methodId: 'card:pm_1',
      );
      expect(find.text(text(extra)), findsOneWidget);
      directlyAbove(
        tester,
        line,
        find.byKey(const ValueKey('route-change-confirm')),
      );
      await tester.tap(find.byKey(const ValueKey('route-change-confirm')));
      await tester.pumpAndSettle();
      expect(find.text(text(extra)), findsOneWidget);
      directlyAbove(
        tester,
        line,
        find.byKey(const ValueKey('route-change-pay')),
      );
    });

    testWidgets('no extra hold needed: no line', (tester) async {
      await pump(
        tester,
        quote(),
        method: 'Visa •••• 4242',
        methodId: 'card:pm_1',
      );
      expect(line, findsNothing);
    });

    testWidgets('cash ride: no line', (tester) async {
      await pump(
        tester,
        quote(cardHold: const Money(4600, 'SEK')),
        method: 'Cash',
        methodId: 'cash',
      );
      expect(line, findsNothing);
    });
  });

  group('pickup move while searching', () {
    Future<void> pump(WidgetTester tester, {Money? cardHold}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: PickupEditCard(
                address: 'Sveavägen 10',
                onSearch: () {},
                onConfirm: () {},
                oldPrice: 190,
                newPrice: 210,
                cardHold: cardHold,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('with an extra hold: shown above Confirm new price', (
      tester,
    ) async {
      const extra = Money(2300, 'SEK');
      await pump(tester, cardHold: extra);
      expect(find.text(text(extra)), findsOneWidget);
      directlyAbove(
        tester,
        line,
        find.byKey(const ValueKey('pickup-edit-confirm')),
      );
    });

    testWidgets('without one: no line', (tester) async {
      await pump(tester);
      expect(line, findsNothing);
    });
  });
}

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}
