// RIDER-CHOOSE-RIDE-V38: shared set-up for the v38 tests (not a test).
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/ride_booking/data/catalog_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';

const v38Promotion = RiderPromotion(
  id: 'p-10',
  title: '10% promo',
  percentOff: 10,
  ridesLeft: 3,
  ridesTotal: 3,
);

/// The catalog the server sends: [ids] only (null: the built-in list),
/// named from [names] (else "Ride `id`").
ApiClient v38CatalogApi(
  List<String>? ids, {
  Map<String, String> names = const {},
  Map<String, String> notes = const {},
}) => ApiClient(
  client: MockClient((request) async {
    if (ids == null || !request.url.path.endsWith('/ride-types')) {
      return http.Response(jsonEncode({'code': 'X'}), 500);
    }
    return http.Response(
      jsonEncode({
        'rideTypes': [
          for (final id in ids)
            {
              'id': id,
              'name': names[id] ?? 'Ride $id',
              'price': 259,
              'description': ?notes[id],
            },
        ],
      }),
      200,
    );
  }),
);

final v38Shot = GlobalKey();

/// Pumps Choose your ride the way the phone shows it.
Future<RideSelectionController> pumpV38(
  WidgetTester tester, {
  Size size = const Size(402, 874),
  double top = 62,
  double bottom = 34,
  double textScale = 1,
  String language = 'en',
  List<String>? ids,
  Map<String, String> names = const {},
  Map<String, String> notes = const {},
  String pickupAddress = 'Genetaleden 9',
  String destinationAddress = 'Alby centrum',
  VoidCallback? onAddStop,
  bool promotion = false,
  bool reduceMotion = false,
  bool settle = true,
  QuoteRepository? quotes,
  Animation<double>? split,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
  tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  final selection = RideSelectionController(
    catalog: RideCatalogController(
      api: v38CatalogApi(ids, names: names, notes: notes),
      cache: MemoryRideCatalogCache(),
    ),
    quotes: quotes ?? CatalogQuoteRepository(),
    flags: FeatureFlags(),
  );
  addTearDown(selection.dispose);
  AppScope.instance.promotion.value = promotion ? v38Promotion : null;
  final page = SelectRide(
    pickupAddress: pickupAddress,
    destinationAddress: destinationAddress,
    onAddStop: onAddStop,
    pickupPosition: const LatLng(59.2390, 17.8440),
    destinationPosition: const LatLng(59.2390, 17.8540),
    selection: selection,
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: v38Shot,
      child: MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          scrollBehavior: const MoveraScrollBehavior(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: split == null
              ? page
              : CategoriesSplit(animation: split, child: page),
        ),
      ),
    ),
  );
  if (settle) await v38Frames(tester, 20);
  // The demo promotion may come back from the mock API: keep the asked one.
  AppScope.instance.promotion.value = promotion ? v38Promotion : null;
  if (settle) await v38Frames(tester, 10);
  return selection;
}

Future<void> v38Frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> v38Close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 10));
  AppScope.instance.promotion.value = null;
  debugDefaultTargetPlatformOverride = null;
}

DraggableScrollableSheet v38Sheet(WidgetTester tester) =>
    tester.widget<DraggableScrollableSheet>(
      find.byKey(const ValueKey('select-ride-sheet')),
    );

/// The sheet's height in px.
double v38SheetPixels(WidgetTester tester) =>
    v38Sheet(tester).controller!.pixels;

/// The three stops in px.
double _stopPixels(WidgetTester t, double fraction) =>
    fraction * v38Sheet(t).controller!.pixels / v38Sheet(t).controller!.size;
double v38LowPixels(WidgetTester t) => _stopPixels(t, v38Sheet(t).minChildSize);
double v38MiddlePixels(WidgetTester t) =>
    _stopPixels(t, v38Sheet(t).snapSizes!.first);
double v38FullPixels(WidgetTester t) =>
    _stopPixels(t, v38Sheet(t).maxChildSize);

/// Moves the sheet to a stop by its controller (no animation).
Future<void> v38JumpTo(WidgetTester tester, String stop) async {
  final sheet = v38Sheet(tester);
  final target = switch (stop) {
    'low' => sheet.minChildSize,
    'middle' => sheet.snapSizes!.first,
    _ => sheet.maxChildSize,
  };
  sheet.controller!.jumpTo(target);
  await v38Frames(tester, 10);
}

/// Owner (final): the chosen ride is always its ordinary row in the list
/// (no card drawn over it); below HIGH it may be drawn swapped up from
/// below the view, so its own place can be off it: offstage widgets count.
/// Only rows in the list match (not the hidden LOW-stop probe).
Finder v38ListTile(String id) => find.descendant(
  of: find.byKey(const ValueKey('select-ride-list')),
  matching: find.byKey(ValueKey('select-ride-tile-$id'), skipOffstage: false),
  skipOffstage: false,
);

/// The framed card of [id]'s row in the list (see [v38ListTile]).
Finder v38ListCard(String id) => find.descendant(
  of: find.byKey(const ValueKey('select-ride-list')),
  matching: find.byKey(ValueKey('select-ride-card-$id'), skipOffstage: false),
  skipOffstage: false,
);

/// The id of the chosen ride (the one whose row is marked selected).
String v38ChosenId(WidgetTester tester) {
  for (final e
      in find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  (w.properties.selected ?? false) &&
                  w.child is Material,
              skipOffstage: false,
            ),
            skipOffstage: false,
          )
          .evaluate()) {
    final tile = find.descendant(
      of: find.byWidget(e.widget, skipOffstage: false),
      matching: find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key! as ValueKey).value}'.startsWith('select-ride-tile-'),
        skipOffstage: false,
      ),
      skipOffstage: false,
    );
    for (final t in tile.evaluate()) {
      return '${(t.widget.key! as ValueKey).value}'.substring(17);
    }
  }
  throw StateError('no chosen ride');
}

/// Where the rider sees [id]'s row: its layout place moved by its swap
/// (the Transform.translate between the slot and the row).
Rect v38ListTileRect(WidgetTester tester, String id) =>
    tester.getRect(v38ListTile(id));

/// Ids of the list rows the rider sees at least 0.5 pt of: drawn (moved
/// by their swap) inside the visible window, from the list's top (under
/// the sheet's fixed header) down to the white footer's top.
List<String> v38RowsSeen(WidgetTester tester) {
  final stack = tester.getRect(
    find.byKey(const ValueKey('select-ride-list-stack')),
  );
  // At the low stop the list is drawn from the chosen card's frame down.
  final edge = tester.widget<ClipRect>(
    find.byKey(const ValueKey('select-ride-list-edge')),
  );
  final top = stack.top + edge.clipper!.getClip(stack.size).top;
  final bottom = tester
      .getRect(find.byKey(const ValueKey('select-ride-footer-top')))
      .top;
  final seen = <String>[];
  for (final e
      in find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey &&
                  '${(w.key! as ValueKey).value}'.startsWith(
                    'select-ride-tile-',
                  ),
              skipOffstage: false,
            ),
            skipOffstage: false,
          )
          .evaluate()) {
    final box = e.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final r = box.localToGlobal(Offset.zero) & box.size;
    final shown =
        (r.bottom < bottom ? r.bottom : bottom) - (r.top > top ? r.top : top);
    if (shown > 0.5) {
      seen.add('${(e.widget.key! as ValueKey).value}'.substring(17));
    }
  }
  return seen;
}

/// The chosen card at the low stop (its row in the list, on the pay card)
/// and the footer's top line.
({double cardBottom, double footerTop}) v38LowFit(WidgetTester tester) => (
  cardBottom: v38ListTileRect(tester, v38ChosenId(tester)).bottom,
  footerTop: tester
      .getRect(find.byKey(const ValueKey('select-ride-footer-drag')))
      .top,
);

/// Test-only demo quotes (never the app's): the catalog's prices with a
/// [discountMinor] on every ride (the promo band and the crossed price),
/// and a [debtMinor] wallet debt (the debt line), as a server could send.
class V38DemoQuotes implements QuoteRepository {
  V38DemoQuotes({this.discountMinor = 0, this.debtMinor = 0});

  final int discountMinor;
  final int debtMinor;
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
      baseMinor: q.baseMinor,
      distanceMinor: q.distanceMinor,
      timeMinor: q.timeMinor,
      bookingFeeMinor: q.bookingFeeMinor,
      surgeMinor: q.surgeMinor,
      discountMinor: discountMinor,
      outstandingFeeMinor: q.outstandingFeeMinor,
      walletDebt: debtMinor > 0 ? Money(debtMinor, q.currency) : q.walletDebt,
      signedPayload: q.signedPayload,
      serverHeld: q.serverHeld,
      pickupAt: q.pickupAt,
      tripSeconds: q.tripSeconds,
      tripMeters: q.tripMeters,
      routePolyline: q.routePolyline,
      pickupEtaSeconds: q.pickupEtaSeconds,
      availability: q.availability,
    );
  }
}

/// The pay row (the light blue card) at the top of the footer.
const kPay = ValueKey('select-ride-payment');

/// The footer's top part: the 8 pt white strip above the pay row. (Its line
/// and shadow are always there: promo_row/pay_line_test.dart.)
const kFooterTop = ValueKey('select-ride-footer-top');

/// Where the chosen car's frame stands at the low stop: on the footer's top
/// (new rider design, owner 2027-01-02, 07-category.png).
double v38FrameLine(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('select-ride-pay-line'))).bottom;

/// Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line): how
/// opaque the footer's strip over the pay row is (0 at LOW, where the chosen
/// card sits on the pay row; 1 from MIDDLE up), so 0 means nothing opaque
/// covers the card. The line and its shadow do not fade any more (owner
/// 2026-12-23); at LOW they stand under the card.
double v38FooterTopAlpha(WidgetTester tester) {
  var alpha = 0.0;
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

/// Pins the app's clock to 12:33:10 today (yesterday before 12:33, so it is
/// never ahead of the phone and quotes stay fresh): the rows' arrival times
/// are drawn in the bundled Roboto, so a golden must not show the minute
/// it ran in. Call from setUp; [v38UnpinClock] from tearDown.
void v38PinClock() {
  final now = DateTime.now();
  var pinned = DateTime(now.year, now.month, now.day, 12, 33, 10);
  if (pinned.isAfter(now)) pinned = pinned.subtract(const Duration(days: 1));
  ServerClock.observeDateHeader(
    HttpDate.format(pinned.toUtc()),
    receivedAt: now,
  );
}

void v38UnpinClock() => ServerClock.reset();
