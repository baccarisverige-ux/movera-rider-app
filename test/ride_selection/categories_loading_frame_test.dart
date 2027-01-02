// Fable 2026-12-15 (frame log, items 7 and 8): before the categories a
// full-screen "Checking your area…" page (zones being read), or a plain
// white spinner page (a saved place's fixed category being opened), showed
// for a moment: a wrong screen of its own. Both are now the categories'
// own frame (route bar and sheet) with a small loader in the sheet.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _origin = LatLng(59.1955, 17.6253);

class _Quotes implements QuoteRepository {
  int calls = 0;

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
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    final atOrigin =
        pickupPoint == null ||
        (pickupPoint.latitude - _origin.latitude).abs() < 1e-6;
    return RideQuote(
      id: 'q-$rideType-$calls-${atOrigin ? 'FIRST' : 'PIN'}',
      rideType: rideType,
      totalMinor: 30000 + (atOrigin ? 0 : 4200),
      currency: 'SEK',
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      signedPayload: 'signature',
      pickupLockMeters: 300,
    );
  }
}

RideSelectionController _selection() => RideSelectionController(
  catalog: RideCatalogController(
    api: ApiClient(
      client: MockClient(
        (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
      ),
    ),
    cache: MemoryRideCatalogCache(),
  ),
  quotes: _Quotes(),
  flags: FeatureFlags(),
);

SelectRide _categories(
  RideSelectionController selection, {
  String? preferred,
  RiderZonesController? zones,
}) => SelectRide(
  pickupAddress: 'Storgatan 12, Södertälje',
  destinationAddress: 'Viksbergsvägen 9, Södertälje',
  pickupPosition: _origin,
  destinationPosition: const LatLng(59.2100, 17.6000),
  selection: selection,
  preferredCategoryId: preferred,
  zones: zones,
);

/// The loading frame [key] is the categories' frame: their route bar,
/// and a sheet holding a small loader.
void _expectFrame(String key) {
  final frame = find.byKey(ValueKey(key));
  expect(frame, findsOneWidget);
  expect(
    // New rider design (owner 2027-01-02): the top box shows the pickup.
    find.descendant(of: frame, matching: find.textContaining('Storgatan')),
    findsWidgets,
    reason: 'the route bar of the categories',
  );
  final sheet = find.descendant(
    of: frame,
    matching: find.byKey(const ValueKey('select-ride-loading-sheet')),
  );
  expect(sheet, findsOneWidget);
  expect(
    find.descendant(
      of: sheet,
      matching: find.byKey(const ValueKey('select-ride-inline-loader')),
    ),
    findsOneWidget,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('item 7: zones being read: the categories frame with a small '
      'loader and "Checking your area…", no page of its own', (tester) async {
    await phone(tester);
    LiveDataOnly.on = true;
    RiderZones.useSamples();
    addTearDown(() {
      LiveDataOnly.on = false;
      RiderZones.useSamples();
    });
    final answer = Completer<http.Response>();
    final zones = RiderZonesController(
      api: ApiClient(client: MockClient((_) => answer.future)),
      store: MemoryRiderZonesStore(),
    );
    final selection = _selection();
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(home: _categories(selection, zones: zones)),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      _expectFrame('checking-area');
    }
    expect(find.text('Checking your area…'), findsOneWidget);
    answer.complete(http.Response(jsonEncode({'zones': []}), 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('item 8: a fixed category being opened: the categories frame '
      'with a small loader, no white page', (tester) async {
    await phone(tester);
    final selection = _selection();
    addTearDown(selection.dispose);
    await tester.pumpWidget(
      MaterialApp(home: _categories(selection, preferred: 'comfort')),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      _expectFrame('select-ride-preferred-holding');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
