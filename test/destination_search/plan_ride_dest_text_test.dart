// PLANRIDE-DEST-TEXT (owner 2026-12-07: "Destination text look so low").
// The text of every Plan your ride row sits centred on its row: in line
// with the dot, the clear (x) button and the map pin, within 0.5 pt.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

const sizes = [Size(320, 568), Size(390, 844), Size(402, 874)];
const scales = [1.0, 1.3, 1.6];

Future<void> pump(
  WidgetTester tester,
  Size size,
  double scale, {
  required String dest,
  required String initial,
  List<String> stops = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(scale),
      ),
      child: MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Klockarvägen 47, 151 62 Södertälje',
          destinationAddress: dest,
          stops: stops,
          stopsSupported: true,
          initialField: initial,
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
}

double cy(WidgetTester t, Finder f) => t.getRect(f).center.dy;

/// The centre of the row's visible text: the hint when empty, else the
/// editable line.
double textCentre(WidgetTester t, String name, bool empty) {
  final field = find.byKey(ValueKey('route-picker-field-$name'));
  if (empty) {
    final hint = find.descendant(
      of: field,
      matching: find.byWidgetPredicate(
        (w) => w is Text && w.style?.color == const Color(0xFF6E767C),
      ),
    );
    return cy(t, hint.first);
  }
  return cy(t, find.descendant(of: field, matching: find.byType(EditableText)));
}

Map<String, double> measure(WidgetTester t, String name, bool empty) {
  final row = find.byKey(ValueKey('route-picker-row-$name'));
  final out = <String, double>{
    'row': cy(t, row),
    'dot': cy(t, find.byKey(ValueKey('route-picker-dot-$name'))),
    'text': textCentre(t, name, empty),
  };
  final pin = find.descendant(
    of: row,
    matching: find.byKey(const ValueKey('route-picker-map-pin')),
  );
  if (pin.evaluate().isNotEmpty) out['pin'] = cy(t, pin);
  final x = find.descendant(of: row, matching: find.byIcon(Icons.close_rounded));
  if (x.evaluate().isNotEmpty) out['x'] = cy(t, x.first);
  return out;
}

void expectCentred(Map<String, double> m, String label) {
  final row = m['row']!;
  for (final e in m.entries) {
    expect(
      (e.value - row).abs(),
      lessThanOrEqualTo(0.5),
      reason: '$label: ${e.key} centre ${e.value} vs row centre $row ($m)',
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final size in sizes) {
    for (final scale in scales) {
      final tag = '${size.width.toInt()}x${size.height.toInt()} @$scale';

      testWidgets('dest-text: hint, destination focused, $tag', (t) async {
        await pump(t, size, scale, dest: '', initial: 'destination');
        expectCentred(measure(t, 'destination', true), '$tag dest hint');
        expectCentred(measure(t, 'pickup', false), '$tag pickup text');
      });

      testWidgets('dest-text: text, destination focused, $tag', (t) async {
        await pump(t, size, scale, dest: '', initial: 'destination');
        await t.enterText(
          find.byKey(const ValueKey('route-picker-field-destination')),
          'Arlan',
        );
        await t.pump(const Duration(seconds: 1));
        expectCentred(measure(t, 'destination', false), '$tag dest text');
      });

      testWidgets('dest-text: pickup focused, destination text not '
          'focused, $tag', (t) async {
        await pump(t, size, scale, dest: 'Arlanda', initial: 'pickup');
        expectCentred(measure(t, 'pickup', false), '$tag pickup focused');
        expectCentred(measure(t, 'destination', false), '$tag dest unfocused');
      });

      testWidgets('dest-text: stop row hint and text, $tag', (t) async {
        await pump(
          t, size, scale,
          dest: '', initial: 'destination', stops: const ['Odengatan 5', ''],
        );
        expectCentred(measure(t, 'stop-0', false), '$tag stop text');
        expectCentred(measure(t, 'stop-1', true), '$tag stop hint');
        expectCentred(measure(t, 'destination', true), '$tag dest hint');
      });
    }
  }
}
