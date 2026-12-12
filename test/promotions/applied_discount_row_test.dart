// PROMOTIONS wire (contract 0.18.213 `Quote.appliedDiscount`): on Choose
// your ride a quote with the server's applied discount shows the full
// price crossed out and what the rider pays (total - discount). A quote
// without one gives the row it gives today.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_price_roll.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';

/// Test-only quotes: the catalog's prices, [lessMinor] lower when asked,
/// with the server's applied discount of [offMinor] when above 0. The
/// total stays the full price, as the server sends it.
class _Quotes implements QuoteRepository {
  _Quotes({this.offMinor = 0, this.lessMinor = 0, this.percentOff});

  final int offMinor;
  final int lessMinor;
  final int? percentOff;
  final CatalogQuoteRepository _inner = CatalogQuoteRepository();

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async {
    final q = await _inner.quote(
      rideType: rideType,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      pickup: pickup,
      destination: destination,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
      stops: stops,
    );
    return RideQuote(
      id: q.id,
      rideType: q.rideType,
      totalMinor: q.totalMinor - lessMinor,
      currency: q.currency,
      expiresAt: q.expiresAt,
      baseMinor: q.baseMinor,
      signedPayload: q.signedPayload,
      serverHeld: q.serverHeld,
      tripSeconds: q.tripSeconds,
      tripMeters: q.tripMeters,
      pickupEtaSeconds: q.pickupEtaSeconds,
      availability: q.availability,
      appliedDiscount: offMinor > 0
          ? AppliedDiscount(
              source: DiscountSource.promotion,
              id: 'prm_x',
              amount: Money(offMinor, q.currency),
              percentOff: percentOff,
            )
          : null,
    );
  }
}

const _off = 2900;

Finder _keyStartsWith(String prefix) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith(prefix),
);

String? _shownPrice(WidgetTester t, String rideId) => t
    .widget<RidePriceRoll>(find.byKey(ValueKey('select-ride-price-$rideId')))
    .serverText;

/// The id of the first ride row on screen.
String _firstRide(WidgetTester t) {
  final key = t.widget(_keyStartsWith('select-ride-price-').first).key!;
  return '${(key as ValueKey).value}'.substring('select-ride-price-'.length);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('with appliedDiscount: the full price is crossed out and the '
      'row shows total - discount', (t) async {
    // 1. Today's row: the full price, as the server's total.
    await pumpV38(t, quotes: _Quotes());
    final ride = _firstRide(t);
    final full = _shownPrice(t, ride)!;
    await v38Close(t);

    // 2. What a quote of (total - discount) with no discount shows.
    await pumpV38(t, quotes: _Quotes(lessMinor: _off));
    final pay = _shownPrice(t, ride)!;
    expect(pay, isNot(full));
    await v38Close(t);

    // 3. The server's applied discount on the full total.
    await pumpV38(t, quotes: _Quotes(offMinor: _off, percentOff: 20));
    expect(_shownPrice(t, ride), pay, reason: 'the new price');
    final old = t.widget<Text>(
      find.byKey(ValueKey('select-ride-old-price-$ride')),
    );
    expect(old.data, full, reason: 'the old price is the full total');
    expect(old.style!.decoration, TextDecoration.lineThrough);
    await v38Close(t);
  });

  testWidgets('with appliedDiscount: a screen reader hears both prices in '
      'one sentence, in en, sv and fr', (t) async {
    await pumpV38(t, quotes: _Quotes());
    final ride = _firstRide(t);
    final full = _shownPrice(t, ride)!;
    await v38Close(t);
    await pumpV38(t, quotes: _Quotes(lessMinor: _off));
    final pay = _shownPrice(t, ride)!;
    await v38Close(t);

    final spoken = {
      'en': 'Now $pay, was $full',
      'sv': 'Nu $pay, tidigare $full',
      'fr': 'Maintenant $pay, au lieu de $full',
    };
    for (final MapEntry(key: language, value: label) in spoken.entries) {
      final handle = t.ensureSemantics();
      await pumpV38(
        t,
        language: language,
        quotes: _Quotes(offMinor: _off),
      );
      final node = t.widget<Semantics>(
        find.byKey(ValueKey('select-ride-price-spoken-$ride')),
      );
      expect(node.properties.label, label);
      expect(node.excludeSemantics, isTrue);
      // In the row's spoken text (other rides may cost the same).
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(label))), findsWidgets);
      // The crossed-out price is not read a second time on its own.
      expect(
        find.ancestor(
          of: find.byKey(ValueKey('select-ride-old-price-$ride')),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      handle.dispose();
      await v38Close(t);
    }
  });

  testWidgets('without appliedDiscount: the row is today\'s (no crossed '
      'price, no spoken pair, no band, the server\'s total)', (t) async {
    await pumpV38(t, quotes: _Quotes());
    final ride = _firstRide(t);
    final full = _shownPrice(t, ride)!;
    expect(_keyStartsWith('select-ride-old-price'), findsNothing);
    expect(_keyStartsWith('select-ride-price-spoken'), findsNothing);
    expect(
      find.byKey(const ValueKey('select-ride-promotion-line')),
      findsNothing,
    );
    // The price widget sits where it always did: straight in its fitted
    // box, with no extra Semantics around it.
    expect(
      find.ancestor(
        of: find.byKey(ValueKey('select-ride-price-$ride')),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label != null,
        ),
      ),
      findsNothing,
    );
    final plainSize = t.getSize(find.byKey(ValueKey('select-ride-card-$ride')));
    await v38Close(t);

    // The same screen from the plain catalog repository (no promotions
    // code in the path): same price text, same row size.
    await pumpV38(t);
    expect(_shownPrice(t, ride), full);
    expect(
      t.getSize(find.byKey(ValueKey('select-ride-card-$ride'))),
      plainSize,
    );
    await v38Close(t);
  });

  test('RideQuote: pay, full and applied amounts', () {
    RideQuote quote({int discountMinor = 0, int? applied}) => RideQuote(
      id: 'q1',
      rideType: 'economy',
      totalMinor: 10000,
      currency: 'SEK',
      expiresAt: DateTime.utc(2030),
      discountMinor: discountMinor,
      appliedDiscount: applied == null
          ? null
          : AppliedDiscount(
              source: DiscountSource.promotion,
              id: 'prm_x',
              amount: Money(applied, 'SEK'),
            ),
    );
    // No discount: today's numbers.
    expect(quote().payMinor, 10000);
    expect(quote().fullMinor, 10000);
    expect(quote().appliedOffMinor, 0);
    // The quote's own discount line (before promotions): total is net.
    expect(quote(discountMinor: 1000).payMinor, 10000);
    expect(quote(discountMinor: 1000).fullMinor, 11000);
    // The server's applied discount: total is the full price.
    expect(quote(applied: 2000).payMinor, 8000);
    expect(quote(applied: 2000).fullMinor, 10000);
    expect(quote(applied: 2000).appliedOffMinor, 2000);
    // Both sent: the applied discount is the one discount, never added up.
    expect(quote(discountMinor: 1000, applied: 2000).payMinor, 8000);
    expect(quote(discountMinor: 1000, applied: 2000).fullMinor, 10000);
    // Never below zero.
    expect(quote(applied: 12000).payMinor, 0);
    expect(quote(applied: 12000).appliedOffMinor, 10000);
  });

  test('409 price_changed_ask: the server\'s full total as what the rider '
      'pays for the quote booked', () {
    Money pay(Money fresh, {int off = 5000}) =>
        priceAskPay(fresh, totalMinor: 25000, offMinor: off, currency: 'SEK');
    // The quote's own total: less its applied discount.
    expect(pay(const Money(25000, 'SEK')), const Money(20000, 'SEK'));
    // No discount on the quote: the amount itself (as before).
    expect(pay(const Money(25000, 'SEK'), off: 0), const Money(25000, 'SEK'));
    // Another amount or currency: as the server sent it, never less.
    expect(pay(const Money(27000, 'SEK')), const Money(27000, 'SEK'));
    expect(pay(const Money(25000, 'EUR')), const Money(25000, 'EUR'));
    // Never below 0.
    expect(pay(const Money(25000, 'SEK'), off: 30000), const Money(0, 'SEK'));
  });

  test('appliedDiscount.percentOff is read; absent or odd values are null', () {
    Map<String, Object?> wire([Object? percent]) => {
      'source': 'promotion',
      'id': 'prm_x',
      'amount': {'amountMinor': 2000, 'currency': 'SEK'},
      'paidBy': 'movera',
      'percentOff': ?percent,
    };
    expect(AppliedDiscount.fromWire(wire(20))!.percentOff, 20);
    expect(AppliedDiscount.fromWire(wire())!.percentOff, isNull);
    expect(AppliedDiscount.fromWire(wire('20'))!.percentOff, isNull);
    expect(AppliedDiscount.fromWire(wire(0))!.percentOff, isNull);
    expect(AppliedDiscount.fromWire(wire(140))!.percentOff, isNull);
  });
}
