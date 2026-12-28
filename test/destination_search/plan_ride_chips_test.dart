// Plan your ride track A step 3 (Fable 2026-12-05, mockup v5): a sideways
// chips row under the box, new booking only. Home and Work always show; an
// unsaved one looks exactly like a saved one (owner 2026-12-06, option B:
// white, same outline, Solar icon, no "+") and opens onSetFavourite; a
// saved chip is a list pick on the ACTIVE field (Fix 1, Fable 2026-12-06). Other saved
// places follow, only when they exist. The Set Home / Set Work list rows
// are gone in every caller. Round 2 (owner A): the same chips row on all
// three screens.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ink = RiderLook.ink;
const _home = 'Klockarvägen 37, 151 62 Södertälje';
const _work = 'Sveavägen 10, 111 57 Stockholm';

Finder _key(String k) => find.byKey(ValueKey(k));

class _Run {
  final finished = <RoutePickerSelection>[];
  final favourites = <String>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<_Run> pump(
    WidgetTester tester, {
    String? title,
    bool locked = false,
    String field = 'destination',
    String? home,
    String? work,
    List<SavedPlaceData> places = const [],
    List<String> stops = const [],
    String pickup = 'Sergels torg 1',
    String destination = '',
    bool newStop = false,
    String? favouriteResult,
    Completer<Map<String, dynamic>?>? finish,
    double width = 390,
    double scale = 1,
  }) async {
    final run = _Run();
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = Size(width * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RoutePickerPage(
          pageTitle: title,
          pickupAddress: pickup,
          destinationAddress: destination,
          stops: stops,
          stopsSupported: true,
          pickupLocked: locked,
          initialField: field,
          openWithNewStop: newStop,
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: home,
          workAddress: work,
          savedPlaces: places,
          recent: const [],
          onSetFavourite: (target) async {
            run.favourites.add(target);
            return favouriteResult;
          },
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (s) {
            run.finished.add(s);
            return finish?.future ?? Future.value(null);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return run;
  }

  Color labelColour(WidgetTester t, String chip) => t
      .widget<Text>(
        find.descendant(of: _key(chip), matching: find.byType(Text)).first,
      )
      .style!
      .color!;

  BoxDecoration pill(WidgetTester t, String chip) =>
      t
              .widget<Container>(
                find
                    .descendant(
                      of: _key(chip),
                      matching: find.byType(Container),
                    )
                    .first,
              )
              .decoration!
          as BoxDecoration;

  String field(WidgetTester t, String k) =>
      t.widget<TextField>(_key(k)).controller!.text;

  group('presence and order', () {
    testWidgets('nothing saved: Home and Work look like saved chips', (
      tester,
    ) async {
      await pump(
        tester,
        places: const [
          SavedPlaceData(title: 'Gym', type: 'gym', address: 'Gymvägen 1'),
        ],
      );
      expect(_key('route-picker-chips'), findsOneWidget);
      expect(_key('route-picker-chip-home'), findsOneWidget);
      expect(_key('route-picker-chip-work'), findsOneWidget);
      final saved = pill(tester, 'route-picker-chip-place-0');
      for (final c in ['home', 'work']) {
        final k = 'route-picker-chip-$c';
        expect(labelColour(tester, k), _ink);
        final d = pill(tester, k);
        expect(d.color, Colors.white);
        expect(d.border, saved.border);
        expect(
          find.descendant(
            of: _key(k),
            matching: find.byIcon(Icons.add_rounded),
          ),
          findsNothing,
        );
      }
    });

    testWidgets('nothing saved: no place chips', (tester) async {
      await pump(tester);
      expect(_key('route-picker-chip-place-0'), findsNothing);
    });

    testWidgets('Home saved, Work not: same look', (tester) async {
      await pump(tester, home: _home);
      expect(labelColour(tester, 'route-picker-chip-home'), _ink);
      expect(labelColour(tester, 'route-picker-chip-work'), _ink);
      expect(
        pill(tester, 'route-picker-chip-work').border,
        pill(tester, 'route-picker-chip-home').border,
      );
    });

    testWidgets('other places follow Work, in saved order', (tester) async {
      await pump(
        tester,
        places: const [
          SavedPlaceData(title: 'Gym', type: 'gym', address: 'Gymvägen 1'),
          SavedPlaceData(title: 'Mamma', type: 'mamma', address: 'Mor 2'),
        ],
      );
      final x = [
        for (final k in ['home', 'work', 'place-0', 'place-1'])
          tester.getTopLeft(_key('route-picker-chip-$k')).dx,
      ];
      for (var i = 1; i < x.length; i++) {
        expect(x[i], greaterThan(x[i - 1]));
      }
      expect(
        find.descendant(
          of: _key('route-picker-chip-place-1'),
          matching: find.text('Mamma'),
        ),
        findsOneWidget,
      );
    });

    // Round 2 (owner 2026-12-06, A "Same chips on all 3"): was "no chips
    // row in change route or adjust pickup".
    testWidgets('chips row in change route and adjust pickup too', (
      tester,
    ) async {
      await pump(tester, title: 'Change route', locked: true, home: _home);
      expect(_key('route-picker-chips'), findsOneWidget);
      await pump(tester, title: 'Adjust pickup', field: 'pickup', home: _home);
      expect(_key('route-picker-chips'), findsOneWidget);
    });

    // Round 2: was "without chips, a saved Home stays a list row".
    testWidgets('a saved Home is a chip, never a list row', (tester) async {
      await pump(tester, title: 'Change route', locked: true, home: _home);
      expect(_key('route-picker-saved-home'), findsNothing);
      await pump(tester, home: _home);
      expect(_key('route-picker-saved-home'), findsNothing);
    });

    testWidgets('Set Home / Set Work list rows are gone in all callers', (
      tester,
    ) async {
      for (final title in [null, 'Change route', 'Adjust pickup']) {
        await pump(tester, title: title);
        expect(find.text('Set Home'), findsNothing, reason: '$title');
        expect(find.text('Set Work'), findsNothing, reason: '$title');
        expect(find.text('Add your home address'), findsNothing);
      }
    });
  });

  group('saved chip tap', () {
    testWidgets('fills the drop-off and finishes like a list pick', (
      tester,
    ) async {
      final run = await pump(tester, home: _home);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished, hasLength(1));
      expect(run.finished.single.destination, _home);
      expect(run.finished.single.destinationPoint, isNull);
      expect(run.finished.single.pickup, 'Sergels torg 1');
    });

    testWidgets('(a) new stop open: Home fills the stop, does not finish', (
      tester,
    ) async {
      final run = await pump(
        tester,
        home: _home,
        destination: 'Odenplan 2',
        newStop: true,
      );
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished, isEmpty);
      expect(field(tester, 'route-picker-field-stop-0'), _home);
      expect(field(tester, 'route-picker-field-destination'), 'Odenplan 2');
    });

    testWidgets('(b) stop row tapped, then Home: fills the stop only', (
      tester,
    ) async {
      final run = await pump(
        tester,
        home: _home,
        destination: 'Odenplan 2',
        stops: const ['Hötorget 1'],
      );
      await tester.tap(_key('route-picker-field-stop-0'));
      await tester.pumpAndSettle();
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished, isEmpty);
      expect(field(tester, 'route-picker-field-stop-0'), _home);
      expect(field(tester, 'route-picker-field-destination'), 'Odenplan 2');
    });

    testWidgets('(c) pickup active, no drop-off: Home is the pickup', (
      tester,
    ) async {
      final run = await pump(tester, home: _home, field: 'pickup');
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished, isEmpty);
      expect(field(tester, 'route-picker-field-pickup'), _home);
      expect(field(tester, 'route-picker-field-destination'), '');
      final dest = tester.widget<TextField>(
        _key('route-picker-field-destination'),
      );
      expect(dest.focusNode!.hasFocus, isTrue);
    });

    testWidgets('pickup active, drop-off filled: Home is the pickup, finish', (
      tester,
    ) async {
      final run = await pump(
        tester,
        home: _home,
        field: 'pickup',
        destination: 'Odenplan 2',
        stops: const ['Hötorget 1'],
      );
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished, hasLength(1));
      expect(run.finished.single.pickup, _home);
      expect(run.finished.single.destination, 'Odenplan 2');
      expect(run.finished.single.stops, ['Hötorget 1']);
    });

    testWidgets('drop-off active: an empty stop row is left out', (
      tester,
    ) async {
      final run = await pump(tester, home: _home, stops: const ['']);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.finished.single.stops, isEmpty);
    });

    testWidgets('the pickup itself is passed on for the too-close check', (
      tester,
    ) async {
      final run = await pump(tester, home: _home, pickup: _home);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      // The caller's onFinish owns "drop-off too close"; the page passes it.
      expect(run.finished.single.destination, _home);
      expect(run.finished.single.pickup, _home);
    });

    testWidgets('book for later: onFinish (the date step) runs, page waits', (
      tester,
    ) async {
      final finish = Completer<Map<String, dynamic>?>();
      final run = await pump(tester, home: _home, finish: finish);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pump();
      expect(run.finished, hasLength(1));
      // A second tap while the next step runs does not finish again.
      await tester.tap(_key('route-picker-chip-home'), warnIfMissed: false);
      await tester.pump();
      expect(run.finished, hasLength(1));
      finish.complete(null);
      await tester.pumpAndSettle();
    });

    testWidgets('a double tap finishes once', (tester) async {
      // onFinish looks the route up (network), so it is still running when
      // the second tap of a double tap lands.
      final finish = Completer<Map<String, dynamic>?>();
      final run = await pump(tester, work: _work, finish: finish);
      await tester.tap(_key('route-picker-chip-work'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(_key('route-picker-chip-work'), warnIfMissed: false);
      await tester.pump();
      expect(run.finished, hasLength(1));
      finish.complete(null);
      await tester.pumpAndSettle();
    });
  });

  group('unsaved chip tap', () {
    for (final target in ['home', 'work']) {
      testWidgets('$target: saved turns the chip normal, books nothing', (
        tester,
      ) async {
        final run = await pump(
          tester,
          destination: 'Odenplan 2',
          favouriteResult: _work,
        );
        await tester.tap(_key('route-picker-chip-$target'));
        await tester.pumpAndSettle();
        expect(run.favourites, [target]);
        expect(labelColour(tester, 'route-picker-chip-$target'), _ink);
        expect(run.finished, isEmpty);
        expect(field(tester, 'route-picker-field-destination'), 'Odenplan 2');
      });
    }

    testWidgets('cancelled: the chip looks the same, nothing booked', (
      tester,
    ) async {
      final run = await pump(tester);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.favourites, ['home']);
      expect(labelColour(tester, 'route-picker-chip-home'), _ink);
      expect(run.finished, isEmpty);
    });
  });

  group('layout and access', () {
    final eight = [
      for (var i = 0; i < 8; i++)
        SavedPlaceData(title: 'Place $i', type: 'gym', address: 'Väg $i'),
    ];

    testWidgets('8 places scroll sideways at 320 pt, no overflow', (
      tester,
    ) async {
      await pump(tester, width: 320, places: eight);
      expect(tester.takeException(), isNull);
      final row = find.descendant(
        of: _key('route-picker-chips'),
        matching: find.byType(Scrollable),
      );
      expect(
        tester.widget<Scrollable>(row.first).axisDirection,
        AxisDirection.right,
      );
      expect(
        tester.getRect(_key('route-picker-chip-place-7')).left,
        greaterThan(320),
      );
    });

    testWidgets('chips are at least 44 pt tall', (tester) async {
      await pump(tester, home: _home, places: eight.take(1).toList());
      for (final k in ['home', 'work', 'place-0']) {
        expect(
          tester.getSize(_key('route-picker-chip-$k')).height,
          greaterThanOrEqualTo(44),
        );
      }
    });

    testWidgets('each chip is a button with a tap action', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        home: _home,
        places: const [
          SavedPlaceData(title: 'Mamma', type: 'mamma', address: 'Mor 2'),
        ],
      );
      for (final (k, label) in [
        ('home', 'Home, ${'Klockarvägen 37'}'),
        ('work', 'Add Work'),
        ('place-0', 'Mamma'),
      ]) {
        final node = tester.getSemantics(_key('route-picker-chip-$k'));
        expect(node.label, startsWith(label), reason: k);
        expect(
          node,
          matchesSemantics(
            isButton: true,
            hasTapAction: true,
            label: node.label,
          ),
          reason: k,
        );
      }
      handle.dispose();
    });

    testWidgets('spoken labels', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        home: _home,
        places: const [
          SavedPlaceData(title: 'Mamma', type: 'mamma', address: 'Mor 2'),
        ],
      );
      expect(
        find.bySemanticsLabel(RegExp('^Home, Klockarvägen')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Add Work'), findsOneWidget);
      expect(find.bySemanticsLabel('Mamma'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('text scale 2.0: chips grow and the row scrolls', (
      tester,
    ) async {
      await pump(tester, places: eight);
      final h1 = tester.getSize(_key('route-picker-chip-home')).height;
      await pump(tester, places: eight, scale: 2);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(_key('route-picker-chip-home')).height,
        greaterThan(h1),
      );
      expect(
        tester.getRect(_key('route-picker-chip-place-7')).left,
        greaterThan(390),
      );
    });

    testWidgets('a long name is cut with an ellipsis inside its chip', (
      tester,
    ) async {
      await pump(
        tester,
        places: const [
          SavedPlaceData(
            title: 'Grandmother summer house by the lake in Dalarna',
            type: 'family',
            address: 'Sjövägen 1',
          ),
        ],
      );
      final text = tester.widget<Text>(
        find.descendant(
          of: _key('route-picker-chip-place-0'),
          matching: find.byType(Text),
        ),
      );
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.maxLines, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
