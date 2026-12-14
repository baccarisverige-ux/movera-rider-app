// AIRPORT-TERMINAL (owner 2026-12-14, contract v0.18.224, 7 confirmed
// mockups in Rules mockups/airport-select-airline-2026-12-14): the airport
// screen. Fails before (no airport feature), passes after.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_parts.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart'
    show PickupPin;
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/shared/styles/route_style.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(
          File('contracts/fixtures/airport_pickup.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

AirportPickup airportFromFixture(String id) => AirportPickup.fromJson(
  (_fixture()['airports'] as List).firstWhere((a) => a['airportId'] == id),
)!;

Widget standInMap(
  BuildContext context,
  CameraPosition initial,
  AirportMapCallbacks callbacks,
) => const ColoredBox(
  key: ValueKey('airport-map-stand-in'),
  color: Color(0xFFECEEF0),
);

Future<AirportTerminalPageState> pumpAirport(
  WidgetTester tester,
  AirportPickup airport, {
  String? initialPointId,
  List<AirportPoint?>? popped,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () async {
                final p = await Navigator.of(context).push<AirportPoint>(
                  MaterialPageRoute(
                    builder: (_) => AirportTerminalPage(
                      airport: airport,
                      initialPointId: initialPointId,
                      mapBuilder: standInMap,
                    ),
                  ),
                );
                popped?.add(p);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return tester.state<AirportTerminalPageState>(
    find.byType(AirportTerminalPage),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(AirportPlaceMemory.clear);

  group('data (contracts/fixtures/airport_pickup.json, unconfirmed seed)', () {
    test('Arlanda has exactly 3 choices; Bromma one; CDG 9; Orly 4', () {
      expect(airportFromFixture('ARN').points.map((p) => p.label), [
        'Terminals 2 & 3',
        'Terminal 4',
        'Terminal 5',
      ]);
      expect(airportFromFixture('BMA').points, hasLength(1));
      expect(airportFromFixture('CDG').points.map((p) => p.label), [
        'Terminal 1',
        for (final l in 'ABCDEFG'.split('')) 'Terminal 2$l',
        'Terminal 3',
      ]);
      expect(airportFromFixture('ORY').points, hasLength(4));
    });

    test('an airport result is inside the radius and names an airport', () {
      final ory = airportFromFixture('ORY');
      expect(
        airportOfResult(
          [ory],
          'Paris Orly Airport',
          'Orly, France · ORY',
          const GeoPoint(48.7262, 2.3652),
        ),
        same(ory),
      );
      // The town of Orly is no airport, nor is an airport word far away.
      expect(
        airportOfResult(
          [ory],
          'Orly',
          'Val-de-Marne, France',
          const GeoPoint(48.7440, 2.3930),
        ),
        isNull,
      );
      expect(
        airportOfResult(
          [ory],
          'Airport Road',
          'Lyon',
          const GeoPoint(45.76, 4.83),
        ),
        isNull,
      );
    });

    test('a place at exactly a picked point carries airportPointId', () {
      final p = airportFromFixture('CDG').point('cdg_2f')!;
      expect(
        ApiQuoteRepository.contractPlace(p.at.latitude, p.at.longitude),
        isNot(contains('airportPointId')),
      );
      AirportPlaceMemory.remember(p);
      expect(
        ApiQuoteRepository.contractPlace(p.at.latitude, p.at.longitude, 'x'),
        {
          'address': 'x',
          'lat': p.at.latitude,
          'lng': p.at.longitude,
          'airportPointId': 'cdg_2f',
        },
      );
      expect(
        ApiQuoteRepository.contractPlace(p.at.latitude + 0.001, p.at.longitude),
        isNot(contains('airportPointId')),
      );
    });

    test('the repository reads enabled airports and one airport', () async {
      final calls = <String>[];
      final fx = _fixture();
      final repo = AirportRepository(
        get: (path) async {
          calls.add(path);
          if (path == '/rider/airports') {
            return {
              'items': [
                for (final a in fx['airports'] as List)
                  {...a as Map<String, dynamic>}..remove('points'),
              ],
            };
          }
          return {
            ...(fx['airports'] as List).firstWhere(
                  (a) => path.endsWith(a['airportId'] as String),
                )
                as Map<String, dynamic>,
          };
        },
      );
      final cdg = await repo.at(49.0080, 2.5665);
      expect(cdg?.code, 'CDG');
      expect(cdg?.points, hasLength(9));
      expect(await repo.at(59.33, 18.06), isNull);
      await repo.at(49.0080, 2.5665);
      expect(calls, ['/rider/airports', '/rider/airports/CDG']);
    });
  });

  group('airport screen', () {
    testWidgets('opens on Terminal (blue pill, white text), CDG title, '
        'wheel, black Confirm; the pin is the Set pickup pin in black', (
      tester,
    ) async {
      final s = await pumpAirport(tester, airportFromFixture('CDG'));
      expect(find.text('Charles de Gaulle (CDG)'), findsOneWidget);
      expect(find.text('Paris · choose your terminal or airline'), findsOne);
      expect(s.airlineMode, isFalse);
      expect(find.byKey(const ValueKey('airport-wheel')), findsOneWidget);
      final pill = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(const ValueKey('airport-tab-terminal')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(
        (pill.decoration! as BoxDecoration).color,
        const Color(0xFF3D72EE),
      );
      final terminalText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('airport-tab-terminal')),
          matching: find.byType(Text),
        ),
      );
      expect(terminalText.style!.color, Colors.white);
      final confirm = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('airport-confirm')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(
        confirm.style!.backgroundColor!.resolve({}),
        const Color(0xFF11181D),
      );
      // Owner order: EXACTLY the Set pickup pin (same widget, lift and
      // drop curves), only black.
      final pin = tester.widget(find.byKey(const ValueKey('airport-pin')));
      expect(pin, isA<PickupPin>());
      expect(pin.runtimeType.toString(), '_PickupPin');
      final pickupPin = pin as PickupPin;
      expect(pickupPin.color, Colors.black);
      final drop = pickupPin.lift as CurvedAnimation;
      expect(drop.curve, Curves.easeOut);
      expect(drop.reverseCurve, Curves.bounceIn);
      expect(
        (drop.parent as AnimationController).duration,
        const Duration(milliseconds: 180),
      );
      expect(
        (drop.parent as AnimationController).reverseDuration,
        const Duration(milliseconds: 520),
      );
      // Set pickup's own pin keeps its colour.
      expect(RiderRouteStyle.pickup, isNot(Colors.black));
    });

    testWidgets('scrolling the wheel ticks each row and moves the pin', (
      tester,
    ) async {
      final sounds = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemSound.play' ||
              call.method == 'HapticFeedback.vibrate') {
            sounds.add('${call.method}:${call.arguments}');
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final s = await pumpAirport(tester, airportFromFixture('CDG'));
      final before = AirportTerminalWheelTick.count;
      expect(s.selected.pointId, 'cdg_t1');
      await tester.drag(
        find.byKey(const ValueKey('airport-wheel')),
        const Offset(0, -38 * 3),
      );
      await tester.pumpAndSettle();
      final moved = s.widget.airport.points.indexOf(s.selected);
      expect(moved, greaterThanOrEqualTo(2));
      // One tick per row passed.
      expect(AirportTerminalWheelTick.count - before, moved);
      expect(sounds, contains('SystemSound.play:SystemSoundType.click'));
      expect(
        sounds,
        contains('HapticFeedback.vibrate:HapticFeedbackType.selectionClick'),
      );
      // The pin is on the chosen point.
      final g = s.pinGround;
      expect(metersBetween(g, s.selected.at), lessThan(1));
    });

    testWidgets('dragging the map snaps the pin to the nearest point and the '
        'wheel follows', (tester) async {
      final cdg = airportFromFixture('CDG');
      final s = await pumpAirport(tester, cdg);
      final f2 = cdg.point('cdg_2f')!;
      s.dragPinTo(GeoPoint(f2.at.latitude + 0.0002, f2.at.longitude - 0.0002));
      await tester.pumpAndSettle();
      expect(s.selected.pointId, 'cdg_2f');
      expect(metersBetween(s.pinGround, f2.at), lessThan(1));
      final wheel = tester.widget<ListWheelScrollView>(
        find.byKey(const ValueKey('airport-wheel')),
      );
      expect(
        (wheel.controller! as FixedExtentScrollController).selectedItem %
            cdg.points.length,
        cdg.points.indexOf(f2),
      );
      // Only the allowed points are shown, as small dots with labels.
      expect(find.byKey(const ValueKey('airport-dot-cdg_2e')), findsOneWidget);
      // Coordinator 2026-12-14: no label next to the pin, and the labels
      // drawn never touch each other, a dot, or leave the map.
      expect(find.byKey(const ValueKey('airport-pin-label')), findsNothing);
      expect(
        find.byKey(const ValueKey('airport-dot-label-cdg_2f')),
        findsNothing,
      );
      final labels = find.byWidgetPredicate(
        (w) =>
            w is Text &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('airport-dot-label-'),
      );
      final dots = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('airport-dot-'),
      );
      final labelRects = [
        for (var k = 0; k < labels.evaluate().length; k++)
          tester.getRect(labels.at(k)),
      ];
      final dotRects = [
        for (var k = 0; k < dots.evaluate().length; k++)
          tester.getRect(dots.at(k)),
      ];
      final screen = tester.getRect(find.byType(AirportTerminalPage));
      for (final (i, a) in labelRects.indexed) {
        expect(
          screen.contains(a.topLeft) && screen.contains(a.bottomRight),
          isTrue,
        );
        for (final b in labelRects.skip(i + 1)) {
          expect(a.overlaps(b), isFalse, reason: '$a / $b');
        }
        for (final d in dotRects) {
          expect(a.overlaps(d), isFalse, reason: 'label $a on dot $d');
        }
      }
    });

    testWidgets('Airline: Popular and A-Z rows with initials; one terminal '
        'moves the pin; several open the pop-up', (tester) async {
      final cdg = airportFromFixture('CDG');
      final s = await pumpAirport(tester, cdg);
      await tester.tap(find.byKey(const ValueKey('airport-tab-airline')));
      await tester.pumpAndSettle();
      expect(s.airlineMode, isTrue);
      // The rider lifts the sheet for the full list.
      await tester.drag(
        find.byKey(const ValueKey('airport-sheet-handle')),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Popular'), findsOneWidget);
      expect(find.text('Terminals 2F, 2E'), findsWidgets);
      final initials = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(
                const ValueKey('airport-airline-popular-air_france'),
              ),
              matching: find.byType(Container),
            )
            .at(1),
      );
      expect(
        (initials.decoration! as BoxDecoration).color,
        const Color(0xFF000000),
      );
      await tester.tap(
        find.byKey(const ValueKey('airport-airline-popular-easyjet')),
      );
      await tester.pumpAndSettle();
      expect(s.selected.pointId, 'cdg_2d');
      await tester.tap(
        find.byKey(const ValueKey('airport-airline-popular-air_france')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('airport-terminal-popup')), findsOne);
      expect(find.text('Choose your terminal'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('airport-popup-cdg_2e')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('airport-popup-confirm')));
      await tester.pumpAndSettle();
      expect(s.selected.pointId, 'cdg_2e');
      // Cancel keeps the choice.
      await tester.tap(
        find.byKey(const ValueKey('airport-airline-popular-air_france')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('airport-popup-cancel')));
      await tester.pumpAndSettle();
      expect(s.selected.pointId, 'cdg_2e');
      // Search filters by name.
      await tester.enterText(
        find.byKey(const ValueKey('airport-airline-search')),
        'delt',
      );
      await tester.pumpAndSettle();
      expect(find.text('Delta'), findsOneWidget);
      expect(find.text('easyJet'), findsNothing);
    });

    testWidgets('Arlanda: the last terminal sits in the middle of the wheel '
        'with rows above and below (the wheel turns round)', (tester) async {
      final arn = airportFromFixture('ARN');
      final s = await pumpAirport(tester, arn);
      s.choose(arn.points.last);
      await tester.pumpAndSettle();
      final wheel = tester.getRect(find.byKey(const ValueKey('airport-wheel')));
      final chosen = tester.getRect(
        find.byKey(ValueKey('airport-wheel-${arn.points.last.pointId}')).first,
      );
      expect((chosen.center.dy - wheel.center.dy).abs(), lessThan(2));
      final first = find.byKey(
        ValueKey('airport-wheel-${arn.points.first.pointId}'),
      );
      expect(
        [
          for (var k = 0; k < first.evaluate().length; k++)
            tester.getRect(first.at(k)).center.dy,
        ].any((y) => y > chosen.center.dy),
        isTrue,
        reason: 'a row below the chosen one',
      );
      expect(s.selected.pointId, arn.points.last.pointId);
    });

    testWidgets('the sheet lifts but always leaves the top 15 % of map, and '
        'pulls down', (tester) async {
      final s = await pumpAirport(tester, airportFromFixture('ARN'));
      expect(s.sheetShare, AirportTerminalPage.openShare);
      await tester.drag(
        find.byKey(const ValueKey('airport-sheet-handle')),
        const Offset(0, -800),
      );
      await tester.pump();
      expect(s.sheetShare, 0.85);
      final top = tester.getTopLeft(
        find.byKey(const ValueKey('airport-sheet')),
      );
      expect(top.dy, closeTo(844 * 0.15, 0.5));
      await tester.drag(
        find.byKey(const ValueKey('airport-sheet-handle')),
        const Offset(0, 800),
      );
      await tester.pump();
      expect(s.sheetShare, AirportTerminalPage.minShare);
    });

    testWidgets('Confirm pops the point and remembers it for the booking', (
      tester,
    ) async {
      final popped = <AirportPoint?>[];
      final arn = airportFromFixture('ARN');
      await pumpAirport(tester, arn, initialPointId: 'arn_t5', popped: popped);
      expect(find.text('Stockholm Arlanda (ARN)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('airport-confirm')));
      await tester.pumpAndSettle();
      expect(popped.single?.pointId, 'arn_t5');
      final t5 = arn.point('arn_t5')!;
      expect(
        AirportPlaceMemory.pointIdAt(t5.at.latitude, t5.at.longitude),
        'arn_t5',
      );
      expect(airportInk, const Color(0xFF1D252C));
    });
  });
}
