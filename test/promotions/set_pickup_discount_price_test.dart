// PROMOTIONS price (contract 0.18.213): after Choose your ride the price the
// rider is shown stays the discounted one (total - appliedDiscount.amount):
// the Set pickup fare box shows the full price, the discount and the total
// to pay. The "price went up" check compares what the rider pays: a discount
// that is gone is a rise that is asked, a discount that appeared is not.
// Book for later: 409 `discount_not_available` books nothing and shows new
// prices. No discount = the box as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';
import 'promo_kit.dart';

final _confirm = find.byKey(const ValueKey('set-pickup-confirm'));
final _popup = find.byKey(const ValueKey('select-ride-price-updated'));
final _accept = find.byKey(const ValueKey('select-ride-price-accept'));
final _close = find.byKey(const ValueKey('select-ride-price-close'));

Finder _onSetPickup(String text) =>
    find.descendant(of: find.byType(SetPickupPage), matching: find.text(text));

Future<void> _openSetPickup(WidgetTester tester) async {
  await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
  await promoSettle(tester, 30);
  expect(_confirm, findsOneWidget);
}

/// Screenshots only (`--dart-define=OUT=`): the sheet is pulled up so the
/// picture shows the fare box; a normal test run does nothing here.
Future<void> _shotWithFareBox(WidgetTester tester, String name) async {
  if (shotDir.isEmpty) return;
  await tester.drag(_confirm, const Offset(0, -500), warnIfMissed: false);
  await promoSettle(tester, 10);
  await shot(tester, name);
  await tester.drag(_confirm, const Offset(0, 500), warnIfMissed: false);
  await promoSettle(tester, 10);
}

void main() {
  // The sheet as it was before Option A (owner 2026-12-12), kept behind
  // the flag (Rule 21); Option A: test/pickup/confirm_sheet_a_test.dart.
  setUp(() => SetPickupPage.optionA = false);
  tearDown(() => SetPickupPage.optionA = true);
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

  testWidgets('Set pickup with a discount: full price, the promotion line '
      'and the total to pay; the booking still names the server\'s quote', (
    tester,
  ) async {
    final server = PromoServer();
    final app = await pumpPromoSelect(tester, server);
    await _openSetPickup(tester);
    final l10n = L10n.current;
    // Ride price 250, Promotion 20 % -50, Total 200.
    expect(_onSetPickup(l10n.ridePrice), findsOneWidget);
    expect(_onSetPickup(kr(promoFull)), findsOneWidget);
    expect(_onSetPickup(l10n.promotionPercent('20')), findsOneWidget);
    expect(_onSetPickup('-${kr(promoOff)}'), findsOneWidget);
    expect(_onSetPickup(l10n.total), findsOneWidget);
    expect(_onSetPickup(kr(promoFull - promoOff)), findsOneWidget);
    await _shotWithFareBox(tester, 'promo-set-pickup-discount');

    await tester.tap(_confirm);
    await promoSettle(tester, 40);
    // Same price as shown: no "price went up" question.
    expect(find.byType(PriceUpdatedDialog), findsNothing);
    // The quote's total stays the server's full price on the wire side.
    expect(app.booking.quoteIds, [
      app.selection.authoritativeQuotes['economy']!.id,
    ]);
    expect(app.booking.totals, [promoFull]);
    expect(app.booking.accepted, [false]);
    await promoClose(tester);
  });

  testWidgets('Set pickup without a discount: the total only, as before', (
    tester,
  ) async {
    final server = PromoServer()..promotion = false;
    final app = await pumpPromoSelect(tester, server);
    await _openSetPickup(tester);
    final l10n = L10n.current;
    expect(_onSetPickup(l10n.total), findsOneWidget);
    expect(_onSetPickup(kr(promoFull)), findsOneWidget);
    expect(_onSetPickup(l10n.ridePrice), findsNothing);
    expect(_onSetPickup(l10n.promotion), findsNothing);
    expect(_onSetPickup(l10n.promotionPercent('20')), findsNothing);
    expect(_onSetPickup(kr(promoFull - promoOff)), findsNothing);
    await _shotWithFareBox(tester, 'promo-set-pickup-plain');

    await tester.tap(_confirm);
    await promoSettle(tester, 40);
    expect(find.byType(PriceUpdatedDialog), findsNothing);
    expect(app.booking.totals, [promoFull]);
    await promoClose(tester);
  });

  // The quote runs out while Set pickup is open and the ride is priced
  // again on Confirm (as test/price_updated case 1).
  Future<PromoApp> requoteOnConfirm(
    WidgetTester tester, {
    required bool promotionFirst,
    required bool promotionAfter,
  }) async {
    final server = PromoServer()
      ..promotion = promotionFirst
      ..ttl = const Duration(seconds: 13);
    final app = await pumpPromoSelect(tester, server);
    await _openSetPickup(tester);
    server
      ..ttl = const Duration(minutes: 5)
      ..promotion = promotionAfter;
    await promoWait(tester, 14);
    await tester.tap(_confirm);
    await promoSettle(tester, 60);
    return app;
  }

  testWidgets('price went up: the discount is gone on the fresh quote (same '
      'total) -> the rider is asked the new price before anything is booked', (
    tester,
  ) async {
    final app = await requoteOnConfirm(
      tester,
      promotionFirst: true,
      promotionAfter: false,
    );
    // Shown 200, now 250: a rise, although the server's total is the same.
    expect(_popup, findsOneWidget);
    expect(
      find.descendant(
        of: _popup,
        matching: find.text(
          L10n.current.bookCategoryForPrice('Movera', kr(promoFull)),
        ),
      ),
      findsOneWidget,
    );
    expect(app.booking.quoteIds, isEmpty);
    await shot(tester, 'promo-price-went-up');

    await tester.tap(_accept);
    await promoSettle(tester, 60);
    expect(app.booking.totals, [promoFull]);
    expect(app.booking.quoteIds.single, endsWith('_plain'));
    expect(app.booking.accepted, [true]);
    await promoClose(tester);
  });

  testWidgets('price went up: the rider says no -> nothing is booked', (
    tester,
  ) async {
    final app = await requoteOnConfirm(
      tester,
      promotionFirst: true,
      promotionAfter: false,
    );
    expect(_popup, findsOneWidget);
    await tester.tap(_close);
    await promoSettle(tester, 40);
    expect(app.booking.quoteIds, isEmpty);
    await promoClose(tester);
  });

  testWidgets('a discount that appeared on the fresh quote is not a rise: '
      'no question, booked at the lower price', (tester) async {
    final app = await requoteOnConfirm(
      tester,
      promotionFirst: false,
      promotionAfter: true,
    );
    expect(find.byType(PriceUpdatedDialog), findsNothing);
    expect(app.booking.quoteIds.single, endsWith('_promo'));
    expect(app.booking.totals, [promoFull]);
    expect(app.booking.accepted, [false]);
    await promoClose(tester);
  });

  testWidgets('same discount on the fresh quote: no question', (tester) async {
    final app = await requoteOnConfirm(
      tester,
      promotionFirst: true,
      promotionAfter: true,
    );
    expect(find.byType(PriceUpdatedDialog), findsNothing);
    expect(app.booking.quoteIds.single, endsWith('_promo'));
    expect(app.booking.accepted, [false]);
    await promoClose(tester);
  });

  testWidgets('Book for later, 409 discount_not_available: nothing is '
      'booked, the rider is told and the new prices are shown', (tester) async {
    final server = PromoServer()..refuseFirstTrip = true;
    final app = await pumpPromoSelect(
      tester,
      server,
      scheduledFor: StockholmSchedule.clampPickup(
        StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
      ),
    );
    final oldPrice = find.byKey(
      const ValueKey('select-ride-old-price-economy'),
    );
    expect(oldPrice, findsOneWidget);
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await promoSettle(tester, 30);
    expect(find.text(L10n.current.confirmAndSchedule), findsOneWidget);
    final roundsBefore = server.quoteRounds;
    await tester.tap(find.text(L10n.current.confirmAndSchedule));
    await promoSettle(tester, 25);

    expect(server.refusedTripBodies, hasLength(1));
    expect(server.tripBodies, isEmpty);
    expect(app.reservations.all, isEmpty);
    expect(find.byKey(const ValueKey('booking-offer-ended')), findsOneWidget);
    expect(find.text(L10n.current.promotionOfferEnded), findsOneWidget);
    expect(server.quoteRounds, greaterThan(roundsBefore));
    // Back on Choose your ride with the new price: nothing crossed out.
    await promoSettle(tester, 20);
    expect(find.text(L10n.current.ctaSchedule('Movera')), findsOneWidget);
    expect(oldPrice, findsNothing);
    expect(
      app.selection.authoritativeQuotes['economy']!.appliedDiscount,
      isNull,
    );
    await promoClose(tester);
  });
}
