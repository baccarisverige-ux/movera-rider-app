// Bug (owner, TestFlight 125 on the TEST server, 2026-12-14): tapping
// "Arlanda Airport" on the search went straight to the category screen.
// Google autocomplete gives no coordinates (movera-server
// src/maps/places.ts autocomplete: title, subtitle, placeId only), so the
// row had no point and airportOfResult returned null. An airport result is
// now known by its name or code among the enabled airports, point or not.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/location/place_search.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/destination_search/application/destination_search_controller.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'airport_search_row_test.dart' show fakeAirports;
import 'airport_terminal_test.dart' show airportFromFixture;

/// What the server's autocomplete answers: no latitude or longitude.
class _GoogleLikeSearch extends DestinationSearchController {
  _GoogleLikeSearch(this.rows) : super(PlaceSearchService());

  final List<PlaceSuggestion> rows;

  @override
  Future<void> suggest(
    String query, {
    GeoPoint? near,
    required void Function(String query, List<PlaceSuggestion> results) onReady,
    void Function(String query)? onFailed,
  }) async => onReady(query, rows);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> open(
    WidgetTester tester,
    List<PlaceSuggestion> rows, {
    void Function(RoutePickerSelection)? onFinish,
  }) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Sveavägen 1, Stockholm',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          airports: fakeAirports(),
          destinationSearch: _GoogleLikeSearch(rows),
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (s) async {
            onFinish?.call(s);
            return null;
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
      find.byKey(const ValueKey('route-picker-field-destination')),
      'Arlanda',
    );
    await tester.pump(RoutePickerPage.suggestDebounce);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('"Stockholm Arlanda Airport" with no point is an airport row '
      'and opens the airport screen', (tester) async {
    RoutePickerSelection? finished;
    await open(tester, const [
      PlaceSuggestion(
        title: 'Stockholm Arlanda Airport',
        subtitle: 'Stockholm-Arlanda, Sverige',
        placeId: 'ChIJ_YMtw2OdX0YRM1xOfqKV-FI',
      ),
    ], onFinish: (s) => finished = s);
    expect(find.byKey(const ValueKey('route-picker-airport-plane')), findsOne);
    expect(find.byKey(const ValueKey('route-picker-airport-tag')), findsOne);
    await tester.tap(find.byKey(const ValueKey('route-picker-row-0')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    expect(finished, isNull);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await tester.pump(const Duration(seconds: 1));
    expect(finished?.destination, startsWith('ARN · Terminals 2 & 3'));
  });

  testWidgets('the TEST server rows: only "Arlanda Airport (ARN)" is the '
      'airport; the train, the area and the town are not', (tester) async {
    await open(tester, const [
      PlaceSuggestion(
        title: 'Arlanda Airport (ARN)',
        subtitle: 'Stockholm-Arlanda, Sverige',
      ),
      PlaceSuggestion(
        title: 'Arlanda Express',
        subtitle: 'Vasaplan, Stockholm, Sverige',
      ),
      PlaceSuggestion(title: 'Arlanda', subtitle: 'Sverige'),
      PlaceSuggestion(title: 'Arlandastad', subtitle: 'Sverige'),
    ]);
    expect(find.byKey(const ValueKey('route-picker-airport-plane')), findsOne);
    final row0 = find.byKey(const ValueKey('route-picker-row-0'));
    expect(
      find.descendant(
        of: row0,
        matching: find.byKey(const ValueKey('route-picker-airport-plane')),
      ),
      findsOne,
    );
  });

  test('no point: the airport word and its code or name decide', () {
    final all = [
      for (final id in ['ARN', 'BMA', 'CDG', 'ORY']) airportFromFixture(id),
    ];
    String? code(String title, String subtitle) =>
        airportOfResult(all, title, subtitle, null)?.code;
    expect(code('Stockholm Arlanda Airport', ''), 'ARN');
    expect(code('Arlanda Airport (ARN)', 'Stockholm-Arlanda, Sverige'), 'ARN');
    expect(code('Bromma flygplats', 'Stockholm, Sverige'), 'BMA');
    expect(code('Aéroport de Paris-Charles de Gaulle', 'Roissy'), 'CDG');
    expect(code('Aéroport de Paris-Orly', 'Orly, France'), 'ORY');
    expect(code('Arlanda Express', 'Vasaplan, Stockholm, Sverige'), isNull);
    expect(code('Orly', 'Val-de-Marne, France'), isNull);
    expect(code('Airport Road', 'Lyon'), isNull);
    expect(code('Göteborg Landvetter Airport', 'Härryda'), isNull);
  });
}
