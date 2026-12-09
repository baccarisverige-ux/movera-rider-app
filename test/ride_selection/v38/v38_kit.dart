// V38 "Choose your ride" (PR #769) target tests: shared set-up (not a test).
// Target: Rules/plan/screens-2026-12-06-cars/built-v38/
// mockup-sheettop-all-cases-v3.png and sheettop-0..5.png.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:shared_preferences/shared_preferences.dart';

export '../choose_ride_v38_harness.dart';

/// The three phones of the supervisor's list.
const v38Phones = <(String, Size, double, double)>[
  ('402x874', Size(402, 874), 62, 34),
  ('390x844', Size(390, 844), 47, 34),
  ('320x568', Size(320, 568), 20, 0),
];

void v38SetUp() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
}

/// The dev catalog prices, with the extras a case needs.
class V38Quotes implements QuoteRepository {
  V38Quotes({
    this.discount = false,
    this.noEta = false,
    this.busy = false,
    this.debt = false,
    this.fee = false,
  });

  bool discount;
  final bool noEta;
  final bool busy;
  final bool debt;
  final bool fee;
  final _base = CatalogQuoteRepository();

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
    final q = await _base.quote(
      rideType: rideType,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      pickup: pickup,
      destination: destination,
      pickupPoint: pickupPoint,
      destinationPoint: destinationPoint,
      stops: stops,
    );
    final cut = discount ? q.totalMinor ~/ 10 : 0;
    final extra = fee ? 3000 : 0;
    return RideQuote(
      id: q.id,
      rideType: rideType,
      totalMinor: q.totalMinor - cut + extra,
      currency: q.currency,
      expiresAt: q.expiresAt,
      baseMinor: q.baseMinor,
      discountMinor: cut,
      outstandingFeeMinor: extra,
      walletDebt: debt ? Money(5000, q.currency) : null,
      signedPayload: q.signedPayload,
      tripSeconds: q.tripSeconds,
      pickupEtaSeconds: noEta || busy ? null : q.pickupEtaSeconds,
      availability: busy ? QuoteAvailability.busy : null,
    );
  }
}

/// The visible handle row (owner option a): 22 pt. The 44 pt touch area
/// keyed [kHandle] overlaps the first card's top padding on purpose.
const double v38HandleRow = 22;

/// The grey handle bar.
// Exact-v2 mockup (owner after TestFlight 92): 48x5, was 38x4.
final v38HandleBar = find.byWidgetPredicate(
  (w) =>
      w is Container &&
      w.constraints == const BoxConstraints.tightFor(width: 48, height: 5),
);

const kHandle = ValueKey('select-ride-sheet-handle');
const kPromo = ValueKey('select-ride-promotion-line');
const kFooter = ValueKey('select-ride-footer-drag');
const kLow = ValueKey('select-ride-low-row-drag');
const kBook = ValueKey('select-ride-book');

Finder v38Card(String id) => find.byKey(ValueKey('select-ride-card-$id'));
Finder v38Tile(String id) => find.byKey(ValueKey('select-ride-tile-$id'));

/// The visible window of the rides: from below the sheet top to the footer.
Rect v38Viewport(WidgetTester tester) {
  final list = tester.getRect(
    find.byKey(const ValueKey('select-ride-list')).first,
  );
  final footer = tester.getRect(find.byKey(kFooter));
  return Rect.fromLTRB(list.left, list.top, list.right, footer.top);
}

/// [inner] lies fully in [outer] (0.5 px slack).
Matcher v38Inside(Rect outer) => predicate<Rect>(
  (r) =>
      r.top >= outer.top - 0.5 &&
      r.bottom <= outer.bottom + 0.5 &&
      r.left >= outer.left - 0.5 &&
      r.right <= outer.right + 0.5,
  'fully inside $outer',
);

/// Ids of the shown ride cards in screen order.
List<String> v38CardIds(WidgetTester tester) {
  final found = <(double, String)>[];
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey &&
                '${(w.key! as ValueKey).value}'.startsWith('select-ride-card-'),
          )
          .evaluate()) {
    final id = '${(e.widget.key! as ValueKey).value}'.substring(17);
    final box = e.renderObject as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) continue;
    if (found.any((f) => f.$2 == id)) continue;
    found.add((box.localToGlobal(Offset.zero).dy, id));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final f in found) f.$2];
}

/// How many of [finder]'s widgets are really drawn: laid out, not inside a
/// zero-height box (the reveal's Align) and not fully transparent.
int v38ShownCount(Finder finder) {
  var n = 0;
  for (final e in finder.evaluate()) {
    RenderObject? r = e.renderObject;
    var shown = r != null && r.attached;
    while (shown && r != null) {
      if (r is RenderBox && r.hasSize && r.size.height < 0.5) shown = false;
      if (r is RenderOpacity && r.opacity == 0) shown = false;
      if (r is RenderAnimatedOpacity && r.opacity.value == 0) shown = false;
      r = r.parent;
    }
    if (shown) n++;
  }
  return n;
}

final v38AnyTag = find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey &&
      '${(w.key! as ValueKey).value}'.startsWith('select-ride-tag-'),
);

/// The pay row (the light blue card) at the top of the footer.
const kPay = ValueKey('select-ride-payment');

/// The footer's top part: its 1 pt line, its shadow and the 8 pt white strip
/// above the pay row.
const kFooterTop = ValueKey('select-ride-footer-top');

/// Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line): how
/// opaque the footer's top line, shadow and strip are (0 at LOW, where the
/// chosen card sits on the pay row; 1 from MIDDLE up). The largest alpha of
/// the three, so 0 means nothing opaque covers the card.
double v38FooterTopAlpha(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(find.byKey(kFooterTop));
  final d = box.decoration as BoxDecoration;
  var alpha = (d.border! as Border).top.color.a;
  for (final s in d.boxShadow ?? const <BoxShadow>[]) {
    if (s.color.a > alpha) alpha = s.color.a;
  }
  for (final strip in tester.widgetList<ColoredBox>(
    find.descendant(
      of: find.byKey(kFooterTop),
      matching: find.byType(ColoredBox),
    ),
  )) {
    // Only the strip above the pay row (the body under it is white).
    final r = tester.getRect(find.byWidget(strip));
    if (r.top <= tester.getRect(find.byKey(kFooterTop)).top + 0.5 &&
        r.height < 20) {
      if (strip.color.a > alpha) alpha = strip.color.a;
    }
  }
  return alpha;
}
