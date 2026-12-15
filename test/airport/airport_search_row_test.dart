// AIRPORT-TERMINAL (owner 2026-12-14): an airport result on the Plan your
// ride search shows a plane and an "Airport" tag; tapping it opens the
// airport screen; the chosen terminal comes back as the place.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

AirportRepository fakeAirports() {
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

  testWidgets('the Arlanda result has the plane and the Airport tag and '
      'opens the airport screen', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    RoutePickerSelection? finished;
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
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (s) async {
            finished = s;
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
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byKey(const ValueKey('route-picker-airport-tag')),
      findsWidgets,
    );
    expect(
      find.byKey(const ValueKey('route-picker-airport-plane')),
      findsWidgets,
    );
    expect(find.text('Airport'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('route-picker-row-0')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AirportTerminalPage), findsOneWidget);
    expect(find.text('Stockholm Arlanda (ARN)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('airport-confirm')));
    await tester.pump(const Duration(seconds: 1));
    expect(finished?.destination, startsWith('ARN · Terminals 2 & 3'));
    expect(finished?.destinationPoint?.latitude, 59.6467);
  });
}
