// PLANRIDE-DEST-TEXT (owner 2026-12-07: "Destination text look so low").
// The text of every Plan your ride row sits centred on its row: in line
// with the dot, the clear (x) button and the map pin, within 0.5 pt.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  bool locked = false,
  double ratio = 3,
}) async {
  tester.view.physicalSize = size * ratio;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Klockarvägen 47, 151 62 Södertälje',
          destinationAddress: dest,
          stops: stops,
          stopsSupported: true,
          initialField: initial,
          pickupLocked: locked,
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
  final x = find.descendant(
    of: row,
    matching: find.byIcon(Icons.close_rounded),
  );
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
          t,
          size,
          scale,
          dest: '',
          initial: 'destination',
          stops: const ['Odengatan 5', ''],
        );
        expectCentred(measure(t, 'stop-0', false), '$tag stop text');
        expectCentred(measure(t, 'stop-1', true), '$tag stop hint');
        expectCentred(measure(t, 'destination', true), '$tag dest hint');
      });
    }
  }

  // ---- Fable PLAN OK conditions (2026-12-08) ----

  // 1. The tap area stays the whole row (UI-4: 48 pt).
  for (final scale in scales) {
    testWidgets('dest-text: field is as tall as its row, taps near the '
        'row edges focus it, @$scale', (t) async {
      await pump(
        t,
        const Size(402, 874),
        scale,
        dest: 'Arlanda',
        initial: 'pickup',
        stops: const ['Odengatan 5'],
      );
      for (final n in ['pickup', 'stop-0', 'destination']) {
        final row = t.getRect(find.byKey(ValueKey('route-picker-row-$n')));
        final field = t.getRect(find.byKey(ValueKey('route-picker-field-$n')));
        expect(
          (field.height - row.height).abs(),
          lessThanOrEqualTo(0.5),
          reason: '$n field ${field.height} vs row ${row.height}',
        );
      }
      for (final n in ['destination', 'stop-0', 'pickup']) {
        for (final top in [true, false]) {
          final row = t.getRect(find.byKey(ValueKey('route-picker-row-$n')));
          final field = t.getRect(
            find.byKey(ValueKey('route-picker-field-$n')),
          );
          await t.tapAt(
            Offset(field.left + 20, top ? row.top + 3 : row.bottom - 3),
          );
          await t.pump(const Duration(milliseconds: 500));
          final edit = t.widget<EditableText>(
            find.descendant(
              of: find.byKey(ValueKey('route-picker-field-$n')),
              matching: find.byType(EditableText),
            ),
          );
          expect(
            edit.focusNode.hasFocus,
            isTrue,
            reason: '$n tap ${top ? 'top' : 'bottom'} @$scale',
          );
        }
      }
    });
  }

  // 2. The caret is centred; hint and typed text share one line.
  RenderEditable editable(WidgetTester t, String n) {
    final el = find
        .descendant(
          of: find.byKey(ValueKey('route-picker-field-$n')),
          matching: find.byType(EditableText),
        )
        .evaluate()
        .first;
    RenderEditable? out;
    void visit(Element e) {
      if (out != null) return;
      final r = e.renderObject;
      if (r is RenderEditable) {
        out = r;
        return;
      }
      e.visitChildren(visit);
    }

    visit(el);
    return out!;
  }

  // The caret runs at real iPhone ratios only (3x big phone, 2x SE size):
  // RenderEditable snaps the caret to a physical pixel, so at ratio 1 the
  // snap alone can move it up to 0.5 pt (Fable 2026-12-08).
  // Caret-only limit 1.0 pt (Fable 2026-12-08, allowed only if over 0.5 at
  // ratio 3). Measured caret minus row centre, the text line itself centred
  // exactly: ratio 3 and ratio 2: -0.60 @1.0, -0.45 @1.3, -0.30 @1.6 (iOS
  // and Android). Text, hint, dot, x and pin stay at 0.5.
  for (final phone in const [(Size(402, 874), 3.0), (Size(320, 568), 2.0)]) {
    for (final scale in scales) {
      testWidgets(
        'dest-text: caret centred empty and typing, hint and text '
        'on one line, ${phone.$1.width.toInt()}x${phone.$1.height.toInt()} '
        'ratio ${phone.$2} @$scale',
        variant: const TargetPlatformVariant({
          TargetPlatform.iOS,
          TargetPlatform.android,
        }),
        (t) async {
          await pump(
            t,
            phone.$1,
            scale,
            dest: '',
            initial: 'destination',
            ratio: phone.$2,
          );
          final row = cy(
            t,
            find.byKey(const ValueKey('route-picker-row-destination')),
          );
          double caret() {
            final re = editable(t, 'destination');
            return re
                .localToGlobal(
                  re
                      .getLocalRectForCaret(
                        re.selection?.extent ?? const TextPosition(offset: 0),
                      )
                      .center,
                )
                .dy;
          }

          expect(
            (caret() - row).abs(),
            lessThanOrEqualTo(1.0),
            reason: 'empty caret ${caret()} vs row $row',
          );
          final hint = textCentre(t, 'destination', true);
          await t.enterText(
            find.byKey(const ValueKey('route-picker-field-destination')),
            'A',
          );
          await t.pump(const Duration(milliseconds: 500));
          expect(
            (caret() - row).abs(),
            lessThanOrEqualTo(1.0),
            reason: 'typing caret ${caret()} vs row $row',
          );
          final typed = textCentre(t, 'destination', false);
          expect(
            (typed - hint).abs(),
            lessThanOrEqualTo(0.5),
            reason: 'hint $hint vs typed $typed (jump on first letter)',
          );
        },
      );
    }
  }

  // 3. Scale 2.0 on the small phone.
  testWidgets('dest-text: 320x568 @2.0 centred, one line, long address '
      'stays one line', (t) async {
    const long = 'Drottning Kristinas väg 123, 114 28 Stockholm, Sverige';
    await pump(t, const Size(320, 568), 2.0, dest: long, initial: 'pickup');
    expect(t.takeException(), isNull);
    expectCentred(measure(t, 'pickup', false), '@2.0 pickup');
    expectCentred(measure(t, 'destination', false), '@2.0 dest long');
    final edit = t.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('route-picker-field-destination')),
        matching: find.byType(EditableText),
      ),
    );
    expect(edit.maxLines, 1);
    expect(
      editable(t, 'destination').size.height,
      lessThan(
        t
            .getRect(find.byKey(const ValueKey('route-picker-row-destination')))
            .height,
      ),
    );
  });

  // 4. Nothing else moves: every route-picker-* rect (except the text
  // fields' inner line) equals main's numbers at 402x874.
  final scenes = <String, Future<void> Function(WidgetTester)>{
    'hint': (t) =>
        pump(t, const Size(402, 874), 1.0, dest: '', initial: 'destination'),
    'typed': (t) => pump(
      t,
      const Size(402, 874),
      1.0,
      dest: 'Arlanda',
      initial: 'destination',
    ),
    'stops': (t) => pump(
      t,
      const Size(402, 874),
      1.0,
      dest: '',
      initial: 'destination',
      stops: const ['Odengatan 5', ''],
    ),
    'locked': (t) => pump(
      t,
      const Size(402, 874),
      1.0,
      dest: 'Arlanda',
      initial: 'destination',
      locked: true,
    ),
  };
  const baselinePath =
      'test/destination_search/fixtures/plan_ride_rects_main.json';
  for (final e in scenes.entries) {
    testWidgets('dest-text: rects equal main, ${e.key}', (t) async {
      await e.value(t);
      final now = <String, String>{};
      for (final el
          in find
              .byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.startsWith(
                      'route-picker-',
                    ),
              )
              .evaluate()) {
        final k = (el.widget.key! as ValueKey<String>).value;
        final r = t.getRect(find.byElementPredicate((x) => x == el));
        now[k] = [
          r.left,
          r.top,
          r.width,
          r.height,
        ].map((v) => v.toStringAsFixed(1)).join(',');
      }
      for (final el in find.byType(IconButton).evaluate()) {
        final b = el.widget as IconButton;
        final r = t.getRect(find.byElementPredicate((x) => x == el));
        now['icon-${b.tooltip}'] = [
          r.left,
          r.top,
          r.width,
          r.height,
        ].map((v) => v.toStringAsFixed(1)).join(',');
      }
      final file = File(baselinePath);
      final all = file.existsSync()
          ? (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>)
          : <String, dynamic>{};
      if (const bool.fromEnvironment('WRITE_BASELINE')) {
        all[e.key] = now;
        file.createSync(recursive: true);
        file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(all));
        return;
      }
      expect(
        now,
        Map<String, String>.from(all[e.key] as Map),
        reason: '${e.key}: a rect moved',
      );
    });
  }
}
