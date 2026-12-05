// Plan your ride track A step 3 (Fable 2026-12-05, mockup v5): a sideways
// chips row under the box, new booking only. Home and Work always show; an
// unsaved one is lighter with "+" and opens onSetFavourite; a saved chip
// fills the drop-off and finishes through _choose -> _finish. Other saved
// places follow, only when they exist. The Set Home / Set Work list rows
// are gone in every caller.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ink = Color(0xFF1D252C);
const _lighter = Color(0xFF5C656C);
const _home = 'Klockarvägen 37, 151 62 Södertälje';
const _work = 'Sveavägen 10, 111 57 Stockholm';

Finder _key(String k) => find.byKey(ValueKey(k));

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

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

  group('presence and order', () {
    testWidgets('nothing saved: lighter Home and Work only', (tester) async {
      await pump(tester);
      expect(_key('route-picker-chips'), findsOneWidget);
      expect(_key('route-picker-chip-home'), findsOneWidget);
      expect(_key('route-picker-chip-work'), findsOneWidget);
      expect(_key('route-picker-chip-place-0'), findsNothing);
      expect(labelColour(tester, 'route-picker-chip-home'), _lighter);
      expect(labelColour(tester, 'route-picker-chip-work'), _lighter);
      for (final c in ['home', 'work']) {
        expect(
          find.descendant(
            of: _key('route-picker-chip-$c'),
            matching: find.byIcon(Icons.add_rounded),
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets('Home saved, Work not', (tester) async {
      await pump(tester, home: _home);
      expect(labelColour(tester, 'route-picker-chip-home'), _ink);
      expect(labelColour(tester, 'route-picker-chip-work'), _lighter);
      expect(
        find.descendant(
          of: _key('route-picker-chip-home'),
          matching: find.byIcon(Icons.add_rounded),
        ),
        findsNothing,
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

    testWidgets('no chips row in change route or adjust pickup', (
      tester,
    ) async {
      await pump(tester, title: 'Change route', locked: true, home: _home);
      expect(_key('route-picker-chips'), findsNothing);
      await pump(tester, title: 'Adjust pickup', field: 'pickup');
      expect(_key('route-picker-chips'), findsNothing);
    });

    testWidgets('without chips, a saved Home stays a list row', (tester) async {
      await pump(tester, title: 'Change route', locked: true, home: _home);
      expect(_key('route-picker-saved-home'), findsOneWidget);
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

    testWidgets('from the pickup or a stop: pickup and stops unchanged', (
      tester,
    ) async {
      for (final from in ['pickup', 'stop']) {
        final run = await pump(
          tester,
          home: _home,
          field: from == 'pickup' ? 'pickup' : 'destination',
          stops: const ['Hötorget 1'],
        );
        if (from == 'stop') {
          await tester.tap(_key('route-picker-field-stop-0'));
          await tester.pumpAndSettle();
        }
        await tester.tap(_key('route-picker-chip-home'));
        await tester.pumpAndSettle();
        expect(run.finished, hasLength(1), reason: from);
        expect(run.finished.single.destination, _home);
        expect(run.finished.single.pickup, 'Sergels torg 1');
        expect(run.finished.single.stops, ['Hötorget 1']);
      }
    });

    testWidgets('an empty stop row is left out (as _finish does today)', (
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
        expect(
          tester
              .widget<TextField>(_key('route-picker-field-destination'))
              .controller!
              .text,
          'Odenplan 2',
        );
      });
    }

    testWidgets('cancelled: the chip stays lighter', (tester) async {
      final run = await pump(tester);
      await tester.tap(_key('route-picker-chip-home'));
      await tester.pumpAndSettle();
      expect(run.favourites, ['home']);
      expect(labelColour(tester, 'route-picker-chip-home'), _lighter);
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

    testWidgets('the lighter label meets 4.5:1 on white', (tester) async {
      await pump(tester);
      final c = labelColour(tester, 'route-picker-chip-home');
      expect(1.05 / (_lum(c) + 0.05), greaterThanOrEqualTo(4.5));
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
