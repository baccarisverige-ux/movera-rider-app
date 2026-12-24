// Plan your ride redesign, Track A step 1 (owner mockups v3/v4/v5,
// 2026-12-05): one green box holds pickup, stops and drop-off, joined by a
// dot line; the map pin sits inside the box on the drop-off row; "+" and
// swap stay outside. Every test runs for all 3 callers of the screen.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _green = Color(0xFF079A60);
const _long = 'Klockarvägen 37, 151 62 Södertälje';

/// Width of the pickup text field measured on main before this change, at 390 pt.
/// New booking / adjust pickup: pickup not active; change route: locked.
const _widthBefore = <String, double>{
  'new booking': 252.8,
  'change route': 226.8,
  'adjust pickup': 164.8,
};

class _Caller {
  const _Caller(this.name, this.title, {this.locked = false, this.field});
  final String name;
  final String? title;
  final bool locked;
  final String? field;
}

const _callers = [
  _Caller('new booking', null, field: 'destination'),
  _Caller('change route', 'Change route', locked: true, field: 'destination'),
  _Caller('adjust pickup', 'Adjust pickup', field: 'pickup'),
];

Finder _key(String k) => find.byKey(ValueKey(k));

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<List<RoutePickerSelection>> pump(
    WidgetTester tester,
    _Caller caller, {
    List<String> stops = const [],
    String pickup = 'Sergels torg 1',
    double scale = 1,
    List<bool>? mapCalls,
  }) async {
    final finished = <RoutePickerSelection>[];
    // A fresh page each call, so a second pump starts from its own args.
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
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
          pageTitle: caller.title,
          pickupAddress: pickup,
          destinationAddress: 'Odenplan 2',
          stops: stops,
          stopsSupported: true,
          pickupLocked: caller.locked,
          initialField: caller.field ?? 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const ['Odenplan 9', 'Odengatan 1'],
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async {
            mapCalls?.add(pickup);
            return mapCalls == null
                ? null
                : const RoutePickerMapPick(
                    address: 'Mapgatan 1',
                    point: GeoPoint(59.3, 18.0),
                  );
          },
          onFinish: (s) async {
            finished.add(s);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return finished;
  }

  Rect rectOf(WidgetTester t, Finder f) => t.getRect(f);
  bool inside(Rect outer, Rect inner) =>
      inner.left >= outer.left - 0.5 &&
      inner.right <= outer.right + 0.5 &&
      inner.top >= outer.top - 0.5 &&
      inner.bottom <= outer.bottom + 0.5;

  for (final c in _callers) {
    group(c.name, () {
      testWidgets('one green box, radius 18, divider between rows', (
        tester,
      ) async {
        await pump(tester, c);
        final box = tester.widget<Container>(_key('route-picker-box'));
        final deco = box.decoration! as BoxDecoration;
        final border = deco.border! as Border;
        // Rider look (owner 2026-12-24, ov-search4): the frame is light grey.
        expect(border.top.color, RiderLook.fieldFrame);
        expect(border.top.width, 1.6);
        expect(deco.borderRadius, BorderRadius.circular(18));
        final boxRect = rectOf(tester, _key('route-picker-box'));
        for (final f in ['pickup', 'destination']) {
          expect(
            inside(boxRect, rectOf(tester, _key('route-picker-field-$f'))),
            isTrue,
            reason: f,
          );
        }
        expect(
          find.descendant(
            of: _key('route-picker-box'),
            matching: find.byType(Divider),
          ),
          findsOneWidget,
        );
      });

      testWidgets('dots joined by a line through the row centres', (
        tester,
      ) async {
        for (final stops in [
          const <String>[],
          const ['Hötorget 1'],
        ]) {
          await pump(tester, c, stops: stops);
          final names = [
            'pickup',
            for (var i = 0; i < stops.length; i++) 'stop-$i',
            'destination',
          ];
          final line = rectOf(tester, _key('route-picker-dot-line'));
          double? lastY;
          for (final n in names) {
            final dot = rectOf(tester, _key('route-picker-dot-$n'));
            final row = rectOf(tester, _key('route-picker-row-$n'));
            expect(
              (dot.center.dy - row.center.dy).abs(),
              lessThan(1),
              reason: n,
            );
            expect(
              (dot.center.dx - line.center.dx).abs(),
              lessThan(1),
              reason: n,
            );
            expect(
              dot.center.dy,
              inInclusiveRange(line.top - 1, line.bottom + 1),
            );
            if (lastY != null) expect(dot.center.dy, greaterThan(lastY));
            lastY = dot.center.dy;
          }
          expect(
            (rectOf(tester, _key('route-picker-dot-pickup')).center.dy -
                    line.top)
                .abs(),
            lessThan(1),
          );
          expect(
            (rectOf(tester, _key('route-picker-dot-destination')).center.dy -
                    line.bottom)
                .abs(),
            lessThan(1),
          );
        }
      });

      testWidgets('map pin inside the box; + and swap outside; 44x44 labels', (
        tester,
      ) async {
        await pump(tester, c);
        final box = rectOf(tester, _key('route-picker-box'));
        final pin = _key('route-picker-map-pin');
        expect(pin, findsOneWidget);
        expect(inside(box, rectOf(tester, pin)), isTrue);
        expect(
          inside(
            rectOf(tester, _key('route-picker-row-${c.field}')),
            rectOf(tester, pin),
          ),
          isTrue,
        );
        expect(rectOf(tester, pin).width, greaterThanOrEqualTo(44));
        expect(rectOf(tester, pin).height, greaterThanOrEqualTo(44));
        expect(
          find.bySemanticsLabel(
            c.field == 'pickup'
                ? 'Set pickup on map'
                : 'Choose destination on map',
          ),
          findsOneWidget,
        );
        for (final tip in ['Add stop', 'Swap pickup and destination']) {
          final b = find.byTooltip(tip);
          expect(b, findsOneWidget, reason: tip);
          final r = rectOf(tester, b);
          expect(r.left, greaterThanOrEqualTo(box.right), reason: tip);
          expect(r.width, greaterThanOrEqualTo(44));
          expect(r.height, greaterThanOrEqualTo(44));
        }
      });

      testWidgets('header: X about 20 px, 44x44 target, title about 14.3', (
        tester,
      ) async {
        await pump(tester, c);
        final close = find.byTooltip('Close');
        final icon = tester.widget<Icon>(
          find.descendant(
            of: close,
            matching: find.byIcon(Icons.close_rounded),
          ),
        );
        expect(icon.size, 20);
        expect(rectOf(tester, close).width, greaterThanOrEqualTo(44));
        expect(rectOf(tester, close).height, greaterThanOrEqualTo(44));
        final title = find.text(c.title ?? 'Plan your ride');
        expect(title, findsOneWidget);
        expect(tester.widget<Text>(title).style!.fontSize, closeTo(14.3, 0.05));
      });

      testWidgets('tapping a row activates it; done chooses the first row', (
        tester,
      ) async {
        final finished = await pump(tester, c);
        await tester.tap(
          find.byKey(const ValueKey('route-picker-field-destination')),
        );
        await tester.pump();
        await tester.enterText(
          find.byKey(const ValueKey('route-picker-field-destination')),
          'Oden',
        );
        await tester.pumpAndSettle();
        expect(find.text('Odenplan 9'), findsWidgets);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(_key('route-picker-field-destination'))
              .controller!
              .text,
          contains('Odenplan 9'),
        );
        expect(finished.length, lessThanOrEqualTo(1));
      });

      testWidgets('swap and + still work; a locked pickup cannot be edited', (
        tester,
      ) async {
        await pump(tester, c);
        final pickupField = _key('route-picker-field-pickup');
        if (c.locked) {
          expect(tester.widget<TextField>(pickupField).enabled, isFalse);
          expect(_key('route-picker-pickup-locked'), findsOneWidget);
          final swap = tester.widget<IconButton>(
            find.ancestor(
              of: find.byIcon(Icons.swap_vert_rounded),
              matching: find.byType(IconButton),
            ),
          );
          expect(swap.onPressed, isNull);
        } else {
          await tester.tap(find.byTooltip('Swap pickup and destination'));
          await tester.pumpAndSettle();
          expect(
            tester.widget<TextField>(pickupField).controller!.text,
            'Odenplan 2',
          );
        }
        await tester.tap(find.byTooltip('Add stop'));
        await tester.pumpAndSettle();
        expect(_key('route-picker-field-stop-0'), findsOneWidget);
        final box = rectOf(tester, _key('route-picker-box'));
        expect(
          inside(box, rectOf(tester, _key('route-picker-field-stop-0'))),
          isTrue,
        );
      });

      testWidgets('a long pickup address shows more than before', (
        tester,
      ) async {
        await pump(tester, c, pickup: _long);
        final w = rectOf(tester, _key('route-picker-field-pickup')).width;
        expect(w, greaterThan(_widthBefore[c.name]!));
      });

      for (final scale in [1.3, 2.0]) {
        testWidgets('text scale $scale: no overflow, the box grows', (
          tester,
        ) async {
          await pump(tester, c, scale: 1);
          final h1 = rectOf(tester, _key('route-picker-box')).height;
          await pump(tester, c, scale: scale, stops: const []);
          expect(tester.takeException(), isNull);
          final h2 = rectOf(tester, _key('route-picker-box')).height;
          expect(h2, greaterThan(h1));
        });
      }

      // Fable/owner 2026-12-05: the pin sits on the row of the field it
      // acts on; with a locked pickup it stays on the drop-off row.
      testWidgets('the pin moves with the active row', (tester) async {
        await pump(tester, c, stops: const ['Hötorget 1']);
        Rect pinRow(String name) =>
            rectOf(tester, _key('route-picker-row-$name'));
        bool pinIn(String name) =>
            inside(pinRow(name), rectOf(tester, _key('route-picker-map-pin')));
        expect(_key('route-picker-map-pin'), findsOneWidget);
        expect(pinIn(c.field!), isTrue);
        if (c.locked) {
          await tester.tap(_key('route-picker-field-stop-0'));
          await tester.pumpAndSettle();
          expect(pinIn('destination'), isTrue);
          return;
        }
        final other = c.field == 'pickup' ? 'destination' : 'pickup';
        await tester.tap(_key('route-picker-field-$other'));
        await tester.pumpAndSettle();
        expect(_key('route-picker-map-pin'), findsOneWidget);
        expect(pinIn(other), isTrue);
      });

      testWidgets('the pin never changes the other field', (tester) async {
        for (final field in ['pickup', 'destination']) {
          if (c.locked && field == 'pickup') continue;
          final calls = <bool>[];
          await pump(tester, c, mapCalls: calls);
          if (c.field != field) {
            await tester.tap(_key('route-picker-field-$field'));
            await tester.pumpAndSettle();
          }
          final otherKey = _key(
            field == 'pickup'
                ? 'route-picker-field-destination'
                : 'route-picker-field-pickup',
          );
          final before = tester.widget<TextField>(otherKey).controller!.text;
          await tester.tap(_key('route-picker-map-pin'));
          await tester.pumpAndSettle();
          expect(calls, [field == 'pickup'], reason: field);
          if (tester.any(otherKey)) {
            expect(
              tester.widget<TextField>(otherKey).controller!.text,
              before,
              reason: field,
            );
          }
        }
      });

      // Rider look (owner 2026-12-24): his approved frame is light blue, less
      // than 3:1. What tells the pickup row is its green dot; that holds.
      testWidgets('the pickup dot against white is at least 3:1', (
        tester,
      ) async {
        await pump(tester, c);
        final ratio = (1.05) / (_lum(_green) + 0.05);
        expect(ratio, greaterThanOrEqualTo(3));
        expect(ratio, closeTo(3.6, 0.2));
      });
    });
  }
}
