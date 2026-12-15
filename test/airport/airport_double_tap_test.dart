// Fable 2026-12-15 (frame log at 600 ms server latency): a double tap on an
// airport row opened TWO airport screens; the second tap came while the
// airport's points were still being read.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/location/place_search.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/application/destination_search_controller.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Rows extends DestinationSearchController {
  _Rows() : super(PlaceSearchService());
  @override
  Future<void> suggest(
    String query, {
    GeoPoint? near,
    required void Function(String query, List<PlaceSuggestion> results) onReady,
    void Function(String query)? onFailed,
  }) async => onReady(query, const [
    PlaceSuggestion(
      title: 'Arlanda Airport (ARN)',
      subtitle: 'Stockholm-Arlanda, Sverige',
    ),
  ]);
}

/// The airport's points answer only when [gate] completes.
AirportRepository _slow(Completer<void> gate) {
  final fx =
      jsonDecode(
            File('contracts/fixtures/airport_pickup.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final all = (fx['airports'] as List).cast<Map<String, dynamic>>();
  return AirportRepository(
    get: (path) async {
      if (path == AirportRepository.path) {
        return {
          'items': [
            for (final a in all) {...a}..remove('points'),
          ],
        };
      }
      await gate.future;
      return all.firstWhere((a) => path.endsWith(a['airportId'] as String));
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('a double tap on an airport row opens ONE airport screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final gate = Completer<void>();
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
          airports: _slow(gate),
          destinationSearch: _Rows(),
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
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
    final row = find.byKey(const ValueKey('route-picker-row-0'));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(row, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 60));
    gate.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byType(AirportTerminalPage, skipOffstage: false),
      findsOneWidget,
    );
  });
}
