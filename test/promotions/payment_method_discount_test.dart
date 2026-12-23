import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';
import 'promo_kit.dart';

/// Plan job 3, rider part: a promotion with every payment method. Every
/// price is asked for the method chosen, so the price shown is the price
/// that method gives; a price with a discount is never booked with another
/// method. Stand-in server with movera-server's rule of today (the discount
/// is for pay in car only).
const _card = 'card:demo-visa-4242';
const _promotion = RiderPromotion(
  id: 'prm_x',
  title: '20 % off',
  percentOff: 20,
  ridesLeft: 2,
  ridesTotal: 2,
);

/// The owner's text (testLang).
const _methodText = {
  'en':
      'This offer does not work with this payment method. '
      'Here is the new price.',
  'sv':
      'Erbjudandet gäller inte med det här betalsättet. '
      'Här är det nya priset.',
  'fr':
      "Cette offre n'est pas valable avec ce mode de paiement. "
      'Voici le nouveau prix.',
};
final _said = find.text(_methodText[testLang]!);
final _oldPrice = find.byKey(const ValueKey('select-ride-old-price-economy'));
final _confirm = find.byKey(const ValueKey('set-pickup-confirm'));
final _popup = find.byKey(const ValueKey('select-ride-price-updated'));

List<Object?> _methods(PromoServer server) => [
  for (final body in server.quoteBodies) body['paymentMethod'],
];

/// The rider picks [brand] on the Payment screen.
Future<void> _pick(WidgetTester tester, PromoApp app, String brand) async {
  final i = app.selection.payments().indexWhere((p) => p.brand == brand);
  expect(i, isNot(-1), reason: '$brand offered');
  app.selection.selectPayment(i);
  await promoSettle(tester, 10);
}

Future<void> _pickOnSetPickup(WidgetTester tester, String brand) async {
  // The sheet up: its pay row shows.
  await tester.drag(_confirm, const Offset(0, -500), warnIfMissed: false);
  await promoSettle(tester, 10);
  await tester.tap(find.byKey(const ValueKey('set-pickup-pay-row')));
  await promoSettle(tester, 15);
  final row = find.byKey(ValueKey('payment-row-$brand'));
  await tester.ensureVisible(row);
  await tester.tap(row);
  await promoSettle(tester, 20);
  final close = find.byKey(const ValueKey('payment-screen-close'));
  if (close.evaluate().isNotEmpty) await tester.tap(close);
  await promoSettle(tester, 15);
  expect(_confirm, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use(testLang);
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });
  tearDown(() => AppScope.instance.promotion.value = null);

  Future<PromoApp> open(
    WidgetTester tester,
    PromoServer server, {
    DateTime? later,
  }) async => pumpPromoSelect(tester, server, scheduledFor: later);

  testWidgets('Choose a ride asks every price for the method chosen', (
    tester,
  ) async {
    final server = PromoServer()..payInCarOnly = true;
    await open(tester, server);
    expect(_methods(server), isNotEmpty);
    expect(_methods(server).toSet(), {'cash'});
    expect(_oldPrice, findsOneWidget);
    await promoClose(tester);
  });

  testWidgets('a card picked while the price has a discount: priced again '
      'for the card, said why, the full price shown and booked', (
    tester,
  ) async {
    final server = PromoServer()..payInCarOnly = true;
    final app = await open(tester, server);
    expect(find.text(kr(promoFull - promoOff)), findsWidgets);
    final asked = server.quoteBodies.length;
    await _pick(tester, app, _card);
    expect(_methods(server).skip(asked).toSet(), {'card'});
    expect(_oldPrice, findsNothing);
    expect(find.text(kr(promoFull - promoOff)), findsNothing);
    expect(find.text(kr(promoFull)), findsWidgets);
    expect(_said, findsOneWidget);
    await promoSettle(tester, 45);

    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await promoSettle(tester, 30);
    await tester.tap(_confirm);
    await promoSettle(tester, 40);
    expect(find.byType(PriceUpdatedDialog), findsNothing);
    expect(app.booking.methods, [_card]);
    expect(app.booking.quoteIds.single, endsWith('_plain'));
    await promoClose(tester);
  });

  testWidgets('back to pay in car: the discount is back, nothing said', (
    tester,
  ) async {
    AppScope.instance.promotion.value = _promotion;
    final server = PromoServer()..payInCarOnly = true;
    final app = await open(tester, server);
    await _pick(tester, app, _card);
    await promoSettle(tester, 45);
    expect(_oldPrice, findsNothing);
    await _pick(tester, app, 'cash');
    expect(_oldPrice, findsOneWidget);
    expect(_said, findsNothing);
    await promoClose(tester);
  });

  testWidgets('no promotion: another method asks no new price', (tester) async {
    final server = PromoServer()..promotion = false;
    final app = await open(tester, server);
    final asked = server.quoteBodies.length;
    await _pick(tester, app, _card);
    await promoSettle(tester, 20);
    expect(server.quoteBodies, hasLength(asked));
    expect(find.text(kr(promoFull)), findsWidgets);
    expect(_said, findsNothing);
    await promoClose(tester);
  });

  testWidgets('the server gives the discount with a card too: the lower '
      'price stays, nothing said', (tester) async {
    final server = PromoServer();
    final app = await open(tester, server);
    await _pick(tester, app, _card);
    expect(_methods(server).last, 'card');
    expect(_oldPrice, findsOneWidget);
    expect(_said, findsNothing);
    await promoClose(tester);
  });

  testWidgets('the card picked on Set pickup: the price there is the '
      "card's before Confirm, and that price is booked with no question", (
    tester,
  ) async {
    // Owner 2026-12-23 (decision 237): the payment opens from here only
    // at an airport; elsewhere it is only to read.
    SetPickupPage.spotLook = false;
    addTearDown(() => SetPickupPage.spotLook = true);
    final server = PromoServer()..payInCarOnly = true;
    final app = await open(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await promoSettle(tester, 30);
    final asked = server.quoteBodies.length;
    await _pickOnSetPickup(tester, _card);
    expect(_methods(server).skip(asked).toSet(), {'card'});
    expect(_said, findsOneWidget);
    await promoSettle(tester, 45);
    await tester.tap(_confirm);
    await promoSettle(tester, 40);
    expect(_popup, findsNothing);
    expect(app.booking.methods, [_card]);
    expect(app.booking.quoteIds.single, endsWith('_plain'));
    expect(app.booking.totals, [promoFull]);
    await promoClose(tester);
  });

  testWidgets('the method changes under Set pickup without its price: the '
      'rise is asked before anything is booked', (tester) async {
    final server = PromoServer()..payInCarOnly = true;
    final app = await open(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await promoSettle(tester, 30);
    // As a saved default that loads late.
    await _pick(tester, app, _card);
    await tester.tap(_confirm);
    await promoSettle(tester, 60);
    expect(_popup, findsOneWidget);
    expect(app.booking.quoteIds, isEmpty);
    await promoClose(tester);
  });

  testWidgets('Book for later with a card: the price shown is the price '
      'booked, no loop', (tester) async {
    LaterRideMethods.debugAllOn = true;
    addTearDown(() => LaterRideMethods.debugAllOn = false);
    final server = PromoServer()..payInCarOnly = true;
    final app = await open(
      tester,
      server,
      later: StockholmSchedule.clampPickup(
        StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
      ),
    );
    await _pick(tester, app, _card);
    await promoSettle(tester, 45);
    expect(_oldPrice, findsNothing);
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await promoSettle(tester, 30);
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await promoSettle(tester, 40);
    expect(server.refusedTripBodies, isEmpty);
    expect(server.tripBodies, hasLength(1));
    expect(server.tripBodies.single['paymentMethod'], 'card');
    expect('${server.tripBodies.single['quoteId']}', endsWith('_plain'));
    expect(_methods(server).last, 'card');
    await promoClose(tester);
  });
}
