import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';

/// Plan job 10 (B13, B15, B16). Quotes as the server sends them since
/// 0.18.213: the full total plus `appliedDiscount`.
class _ServerQuotes implements QuoteRepository {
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
      totalMinor: q.totalMinor,
      currency: q.currency,
      expiresAt: q.expiresAt,
      signedPayload: q.signedPayload,
      serverHeld: q.serverHeld,
      appliedDiscount: AppliedDiscount(
        source: DiscountSource.promotion,
        id: 'p-10',
        amount: Money(2590, q.currency),
        percentOff: 10,
      ),
    );
  }
}

/// The promotion as movera-server src/promotions/view.ts sends it.
Map<String, Object?> _wire() => {
  'id': 'p-10',
  'title': '10% promo',
  'percentOff': 10,
  'ridesLeft': 3,
  'ridesTotal': 3,
  'look': {'bandColour': '#7A0019', 'tagColour': '#AA5500'},
};

const _band = ValueKey('select-ride-promo-row');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('control: the old discount field shows the band', (t) async {
    await pumpV38(
      t,
      promotion: true,
      quotes: V38DemoQuotes(discountMinor: 2590),
    );
    final n = find.byKey(_band).evaluate().length;
    await v38Close(t);
    expect(n, 1);
  });

  testWidgets('B13: appliedDiscount shows the band', (t) async {
    await pumpV38(t, promotion: true, quotes: _ServerQuotes());
    // The row does show the discount (so the quote is right).
    final crossed = find
        .byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key! as ValueKey).value}'.startsWith(
                'select-ride-old-price-',
              ),
        )
        .evaluate()
        .length;
    final n = find.byKey(_band).evaluate().length;
    await v38Close(t);
    expect(crossed, greaterThan(0), reason: 'set-up: the row has a discount');
    expect(n, 1, reason: 'the band shows with the server\'s discount');
  });

  test('B16: the server\'s bandColour and tagColour are read', () {
    final p = RiderPromotion.fromJson(_wire())!;
    expect(
      [p.textColour, p.priceTagColour],
      [0xFF7A0019, 0xFFAA5500],
      reason: 'the two colours the admin chose',
    );
  });

  testWidgets('B16: the price tag has the admin\'s colour', (t) async {
    await pumpV38(t, promotion: true, quotes: _ServerQuotes());
    AppScope.instance.promotion.value = RiderPromotion.fromJson(_wire());
    await v38Frames(t, 3);
    final icons = t
        .widgetList<Icon>(find.byIcon(Icons.local_offer_rounded))
        // The rows' tags (the promotion row's own is 16).
        .where((i) => i.size == 12)
        .map((i) => i.color)
        .toSet();
    await v38Close(t);
    expect(icons, isNotEmpty, reason: 'set-up: a price tag is shown');
    expect(icons, {const Color(0xFFAA5500)});
  });

  testWidgets('B15: the first tap on the tucked tab opens the card, not the '
      'search', (t) async {
    var searches = 0;
    PromoTab.autoOpened.add(v38Promotion.id); // It opened once already.
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PromoTab(
            promotion: v38Promotion,
            onOpenSearch: () => searches++,
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    final state = t.state<PromoTabState>(find.byType(PromoTab));
    expect(state.openness, 0, reason: 'set-up: tucked');
    await t.tapAt(
      t.getRect(find.byKey(const ValueKey('promo-tab'))).centerRight -
          const Offset(12, 0),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 1200));
    final open = state.openness;
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());
    expect(
      (searches, open > 0.9),
      (0, true),
      reason: '(searches opened, card open) after one tap',
    );
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);
}
