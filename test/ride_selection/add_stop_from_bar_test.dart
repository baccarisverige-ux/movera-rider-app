// Job 7 idea 2 (owner approved 2026-12-01, mockup
// Rules/plan/screens-2026-12-04-choose-ride-mockups/2-topbar-*): a round "+"
// in the Choose your ride top bar reopens Plan your ride with a new stop.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/map_landing.dart';

class _Geocoder implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async {
    if (query.startsWith('Qwxzv')) return null;
    return PlaceResult(address: query, point: const GeoPoint(59.35, 18.07));
  }

  @override
  Future<String?> reverse(GeoPoint point) async => null;
}

class _Quotes implements QuoteRepository {
  final stopsSeen = <List<String>>[];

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
    stopsSeen.add([for (final s in stops) s.address]);
    return RideQuote(
      id: 'q-$rideType-${stopsSeen.length}',
      rideType: rideType,
      totalMinor: 25900,
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'sig',
    );
  }
}

const _plus = ValueKey('select-ride-add-stop');
const _bar = ValueKey('select-ride-top-bar');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  RideSelectionController selectionWith(QuoteRepository quotes) {
    final catalog = RideCatalogController(
      api: ApiClient(
        client: MockClient(
          (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
        ),
      ),
      cache: MemoryRideCatalogCache(),
    );
    return RideSelectionController(catalog: catalog, quotes: quotes);
  }

  Future<_Quotes> pump(
    WidgetTester tester, {
    List<String> stops = const [],
    VoidCallback? onAddStop,
  }) async {
    // The mockup's phone.
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final quotes = _Quotes();
    final selection = selectionWith(quotes);
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SelectRide(
                      pickupAddress: 'Sveavägen 1',
                      destinationAddress: 'Odenplan, Stockholm',
                      pickupPosition: const LatLng(59.3293, 18.0686),
                      destinationPosition: const LatLng(59.3429, 18.0496),
                      stops: stops,
                      geocoding: _Geocoder(),
                      selection: selection,
                      booking: BookingController(),
                      onAddStop: onAddStop,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return quotes;
  }

  group('the "+" button', () {
    testWidgets('shows with onAddStop: 44x44 at least, with a spoken label', (
      tester,
    ) async {
      await pump(tester, onAddStop: () {});
      final plus = find.byKey(_plus);
      expect(plus, findsOneWidget);
      final size = tester.getSize(plus);
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Add stop'), findsOneWidget);
      semantics.dispose();
      // Sits at the bar's right end, after the address field.
      final bar = tester.getRect(find.byKey(_bar));
      expect(tester.getRect(plus).right, closeTo(bar.right, 12));
    });

    testWidgets('absent without onAddStop (the upgrade screen)', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byKey(_plus), findsNothing);
      expect(find.byKey(_bar), findsOneWidget);
    });

    testWidgets('absent at the zone maximum of stops', (tester) async {
      await pump(
        tester,
        stops: const ['KTH, Stockholm', 'Odenplan, Stockholm', 'Slussen'],
        onAddStop: () {},
      );
      expect(find.byKey(_plus), findsNothing);
    });

    testWidgets('a tap hands back to the flow once and closes the screen; '
        'a double tap opens one screen', (tester) async {
      var asked = 0;
      await pump(tester, onAddStop: () => asked++);
      await tester.tap(find.byKey(_plus));
      await tester.tap(find.byKey(_plus), warnIfMissed: false);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(asked, 1);
      expect(find.byType(SelectRide), findsNothing);
    });

    testWidgets('Fable 2: "+" does nothing while a booking is in flight: '
        'tap Book, then "+": the screen stays, nothing asked', (tester) async {
      var asked = 0;
      await pump(tester, onAddStop: () => asked++);
      final plusAt = tester.getCenter(find.byKey(_plus));
      await tester.tap(find.byKey(const ValueKey('select-ride-book')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(_plus, skipOffstage: false), findsNothing);
      await tester.tapAt(plusAt);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(asked, 0);
      expect(find.byType(SelectRide, skipOffstage: false), findsOneWidget);
    });

    testWidgets('the rest of the bar works as today: back closes, nothing '
        'asked', (tester) async {
      var asked = 0;
      await pump(tester, onAddStop: () => asked++);
      await tester.tap(find.byTooltip('Back'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(asked, 0);
      expect(find.byType(SelectRide), findsNothing);
    });
  });

  group('the bar height', () {
    testWidgets('measured at 402x874: the mockup height, 76 obstruction', (
      tester,
    ) async {
      await pump(tester, onAddStop: () {});
      final h = tester.getSize(find.byKey(_bar)).height;
      expect(h, mockupTopBarHeight);
      expect(selectRideTopObstruction(h), 76);
      expect(selectRideTopObstruction(null), 76, reason: 'first frame');
    });

    testWidgets('with a via line and the stops notice the bar grows and the '
        'obstruction follows', (tester) async {
      final quotes = await pump(
        tester,
        stops: const ['KTH, Stockholm', 'Qwxzv Plats 999'],
        onAddStop: () {},
      );
      expect(find.text('via KTH'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('select-ride-stops-left-out')),
        findsOneWidget,
      );
      expect(quotes.stopsSeen.last, ['KTH, Stockholm']);
      final h = tester.getSize(find.byKey(_bar)).height;
      expect(h, greaterThan(mockupTopBarHeight));
      expect(selectRideTopObstruction(h), greaterThan(76));
      // Fable small: a long notice keeps its bottom padding inside the
      // grey field (8 of the field and 6 of its own).
      final notice = find.byKey(const ValueKey('select-ride-stops-left-out'));
      final field = find.ancestor(
        of: notice,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color ==
                  const Color(0xFFF1F1EF),
        ),
      );
      expect(field, findsOneWidget);
      expect(
        tester.getRect(field).bottom - tester.getRect(notice).bottom,
        greaterThanOrEqualTo(14),
      );
      // ignore: avoid_print
      print('bar with via + notice: $h -> ${selectRideTopObstruction(h)}');
    });
  });
}
