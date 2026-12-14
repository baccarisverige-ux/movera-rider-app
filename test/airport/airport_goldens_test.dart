// AIRPORT-TERMINAL (owner 2026-12-14): screenshots of the BUILT airport
// screen (real widgets, real Poppins; a calm map stand-in because map tiles
// do not draw in a test), next to the 7 confirmed mockups in Rules
// mockups/airport-select-airline-2026-12-14. Update with
//   flutter test --update-goldens test/airport/airport_goldens_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'airport_search_row_test.dart' show fakeAirports;
import 'airport_terminal_test.dart' show airportFromFixture;

/// A calm airport map (terminal blocks, an access road), like the mockups.
class _MapStandIn extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEF0),
    );
    final block = Paint()..color = const Color(0xFFE0E3E7);
    final inner = Paint()..color = const Color(0xFFD5D8DD);
    canvas.drawRRect(
      RRect.fromLTRBR(20, 60, size.width - 20, 330, const Radius.circular(18)),
      block,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(90, 140, size.width - 70, 240, const Radius.circular(12)),
      inner,
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 16
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(0, 400)
        ..quadraticBezierTo(size.width * 0.5, 250, size.width, 260),
      road,
    );
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

AirportMapCallbacks? _callbacks;

Widget _map(
  BuildContext context,
  CameraPosition initial,
  AirportMapCallbacks c,
) {
  _callbacks = c;
  return CustomPaint(painter: _MapStandIn(), size: Size.infinite);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<AirportTerminalPageState> _open(
  WidgetTester tester,
  AirportPickup airport, {
  String? at,
}) async {
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: AirportTerminalPage(
        airport: airport,
        initialPointId: at,
        mapBuilder: _map,
      ),
    ),
  );
  await _settle(tester);
  return tester.state(find.byType(AirportTerminalPage));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('1 search: the Orly airport row', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RoutePickerPage(
          pickupAddress: 'Gare du Nord, Paris',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(48.8809, 2.3553),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          airports: fakeAirports(),
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
      find.byKey(const ValueKey('route-picker-field-destination')),
      'Orly',
    );
    await tester.pump(RoutePickerPage.suggestDebounce);
    await _settle(tester);
    expect(find.byKey(const ValueKey('route-picker-airport-tag')), findsOne);
    await expectLater(
      find.byType(RoutePickerPage),
      matchesGoldenFile('goldens/airport_1_search_orly.png'),
    );
  });

  testWidgets('2 terminal wheel (CDG 2B)', (tester) async {
    await _open(tester, airportFromFixture('CDG'), at: 'cdg_2b');
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_2_terminal_wheel.png'),
    );
  });

  testWidgets('3 airline list, then lifted', (tester) async {
    await _open(tester, airportFromFixture('CDG'), at: 'cdg_2f');
    await tester.tap(find.byKey(const ValueKey('airport-tab-airline')));
    await _settle(tester);
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_3_airline_initials.png'),
    );
    await tester.drag(
      find.byKey(const ValueKey('airport-sheet-handle')),
      const Offset(0, -500),
    );
    await _settle(tester);
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_4_airline_expanded.png'),
    );
  });

  testWidgets('5 multi-terminal pop-up (Air France)', (tester) async {
    await _open(tester, airportFromFixture('CDG'), at: 'cdg_2f');
    await tester.tap(find.byKey(const ValueKey('airport-tab-airline')));
    await _settle(tester);
    await tester.tap(
      find.byKey(const ValueKey('airport-airline-popular-air_france')),
    );
    await _settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/airport_5_terminal_popup.png'),
    );
  });

  testWidgets('6 pin snapped on 2F; 7 dragging', (tester) async {
    final cdg = airportFromFixture('CDG');
    final s = await _open(tester, cdg);
    final f2 = cdg.point('cdg_2f')!;
    s.dragPinTo(GeoPoint(f2.at.latitude + 0.0003, f2.at.longitude + 0.0004));
    await _settle(tester);
    expect(s.selected.pointId, 'cdg_2f');
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_6_pin_snap.png'),
    );
    // Dragging: the pin lifts, every point shows as a dot.
    _callbacks!.onMoveStarted();
    _callbacks!.onMove(
      CameraPosition(
        target: LatLng(f2.at.latitude - 0.0012, f2.at.longitude - 0.002),
        zoom: AirportTerminalPage.zoom,
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_7_pin_dragging.png'),
    );
    _callbacks!.onIdle();
    await _settle(tester);
  });

  testWidgets('8 Arlanda: exactly 3 choices', (tester) async {
    await _open(tester, airportFromFixture('ARN'), at: 'arn_t5');
    // The wheel turns round, so a row can show twice; the choices are 3.
    final names = {
      for (final e in find.textContaining('Terminal').evaluate())
        if ((e.widget as Text).key case ValueKey<String>(
          :final value,
        ) when value.startsWith('airport-wheel-'))
          (e.widget as Text).data,
    };
    expect(names, {'Terminals 2 & 3', 'Terminal 4', 'Terminal 5'});
    await expectLater(
      find.byType(AirportTerminalPage),
      matchesGoldenFile('goldens/airport_8_arlanda.png'),
    );
  });
}
