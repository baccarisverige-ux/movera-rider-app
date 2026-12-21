// Plan your ride track A step 2 (Fable 2026-12-05): every text on the
// screen is 0.8 x its size on main, never under the 11 pt floor, through
// the screen's own text helper. The header title (14.3, set in step 1) and
// the bottom button label keep their sizes. Runs for all 3 callers.
//
// Old -> new (main -> this step):
//   field text and hint ........ 16.5 -> 13.2  (mockup v3/v5 field text)
//   suggestion / place title ... 16   -> 12.8
//   suggestion subtitle ........ 14   -> 11.2  (mockup grey address)
//   distance (km) .............. 14   -> 11.2  (mockup 9.2; floor 11 wins)
//   "Recent" section label ..... 13   -> 11    (10.4, floored)
//   no-address body ............ 13.5 -> 11    (10.8, floored)
//   max-stops note ............. 12.5 -> 11    (10.0, floored)
//   header title ............... 14.3 -> 14.3  (unchanged)
//   bottom button label ........ 16   -> 16    (unchanged)
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../ride_selection/real_fonts.dart';

const _long = 'Klockarvägen 37, 151 62 Södertälje';

class _Caller {
  const _Caller(this.name, this.title, this.field, {this.locked = false});
  final String name;
  final String? title;
  final String field;
  final bool locked;
}

const _callers = [
  _Caller('new booking', null, 'destination'),
  _Caller('change route', 'Change route', 'destination', locked: true),
  _Caller('adjust pickup', 'Adjust pickup', 'pickup'),
];

Finder _key(String k) => find.byKey(ValueKey(k));

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _onWhite(Color c) => 1.05 / (_lum(c) + 0.05);

/// Real glyph widths for the "address fits" check: the Roboto that ships
/// with the Flutter SDK stands in for Poppins (the test font draws every
/// glyph as a full square, so nothing long would ever fit).
Future<void> _fonts() async {
  final root = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  final roboto = '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf';
  if (!File(roboto).existsSync()) return;
  for (final family in [
    'Poppins_regular',
    'Poppins_500',
    'Poppins_600',
    'Poppins_700',
  ]) {
    await (FontLoader(family)..addFont(
          Future.value(ByteData.sublistView(File(roboto).readAsBytesSync())),
        ))
        .load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await _fonts();
    await loadAppInter();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> pump(
    WidgetTester tester,
    _Caller c, {
    String pickup = 'Sergels torg 1',
    List<String> stops = const [],
    double scale = 1,
  }) async {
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
          pageTitle: c.title,
          pickupAddress: pickup,
          destinationAddress: 'Odenplan 2',
          stops: stops,
          stopsSupported: true,
          pickupLocked: c.locked,
          initialField: c.field,
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const ['Odenplan 9, Stockholm', 'Odengatan 1, Stockholm'],
          recentPoints: const {
            'Odenplan 9, Stockholm': GeoPoint(59.343, 18.049),
          },
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double sizeOf(WidgetTester t, Finder text) =>
      t.widget<Text>(text).style!.fontSize!;

  for (final c in _callers) {
    group(c.name, () {
      testWidgets('field text and hint are 13.2 (was 16.5)', (tester) async {
        await pump(tester, c);
        final field = tester.widget<TextField>(
          _key('route-picker-field-${c.field}'),
        );
        expect(field.style!.fontSize, closeTo(13.2, 0.01));
        expect(field.decoration!.hintStyle!.fontSize, closeTo(13.2, 0.01));
      });

      // Step 4 (Fable 2026-12-06): the km moved under the icon at 11 pt
      // (_t(12), floor 11); it was 11.2 on the right.
      testWidgets('list sizes: title 12.8, subtitle 11.2, km 11, '
          'Recent 11', (tester) async {
        await pump(tester, c);
        expect(
          sizeOf(tester, find.text('Odenplan 9').first),
          closeTo(12.8, .01),
        );
        expect(
          sizeOf(tester, find.text('Stockholm').first),
          closeTo(11.2, .01),
        );
        expect(sizeOf(tester, find.text('Recent')), closeTo(11, .01));
        final km = find.textContaining(RegExp(r'km$'));
        if (km.evaluate().isNotEmpty) {
          expect(sizeOf(tester, km.first), closeTo(11, .01));
        }
      });

      testWidgets('max-stops note 11 (was 12.5)', (tester) async {
        await pump(tester, c, stops: const ['Hötorget 1']);
        expect(
          sizeOf(tester, _key('route-picker-max-stops')),
          closeTo(11, .01),
        );
      });

      testWidgets('title and button keep their sizes', (tester) async {
        await pump(tester, c);
        expect(
          sizeOf(tester, find.text(c.title ?? 'Plan your ride')),
          closeTo(14.3, .01),
        );
        final button = find.descendant(
          of: _key('route-picker-done'),
          matching: find.byType(Text),
        );
        if (button.evaluate().isNotEmpty) {
          expect(sizeOf(tester, button), 16);
        }
      });

      testWidgets('a highlighted match is bold at 12.8', (tester) async {
        await pump(tester, c);
        await tester.enterText(_key('route-picker-field-${c.field}'), 'Oden');
        await tester.pumpAndSettle();
        final rich = <TextSpan>[];
        for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
          r.text.visitChildren((span) {
            if (span is TextSpan && span.text == 'Oden') rich.add(span);
            return true;
          });
        }
        expect(rich, isNotEmpty);
        expect(rich.first.style!.fontWeight, FontWeight.w700);
        expect(rich.first.style!.fontSize, closeTo(12.8, .01));
      });

      testWidgets('the long pickup address fits on one line at 390 pt', (
        tester,
      ) async {
        await pump(tester, c, pickup: _long);
        // As in the mockup, the pickup is shown, not being edited: while
        // the rider edits it, its row also carries clear and the map pin
        // (2 x 44 pt) and the text scrolls inside the field.
        if (c.field == 'pickup') {
          await tester.tap(_key('route-picker-field-destination'));
          await tester.pumpAndSettle();
        }
        final field = _key('route-picker-field-pickup');
        final style = tester.widget<TextField>(field).style!;
        final painter = TextPainter(
          text: TextSpan(text: _long, style: style),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final room = tester
            .getSize(
              find.descendant(of: field, matching: find.byType(EditableText)),
            )
            .width;
        expect(painter.width, lessThanOrEqualTo(room));
        expect(tester.widget<TextField>(field).controller!.text, _long);
      });

      testWidgets('icons and 44 pt targets do not shrink', (tester) async {
        await pump(tester, c);
        expect(
          tester
              .widget<Icon>(
                find.descendant(
                  of: find.byTooltip('Close'),
                  matching: find.byType(Icon),
                ),
              )
              .size,
          20,
        );
        for (final f in [
          find.byTooltip('Close'),
          find.byTooltip('Add stop'),
          find.byTooltip('Swap pickup and destination'),
          _key('route-picker-map-pin'),
        ]) {
          final r = tester.getRect(f);
          expect(r.width, greaterThanOrEqualTo(44));
          expect(r.height, greaterThanOrEqualTo(44));
        }
        // Step 3: the unsaved chips also carry a "+", so look inside the
        // buttons themselves.
        for (final tip in ['Add stop', 'Swap pickup and destination']) {
          final icon = find.descendant(
            of: find.byTooltip(tip),
            matching: find.byType(Icon),
          );
          expect(tester.widget<Icon>(icon).size, 26);
        }
      });

      testWidgets('rows are 48 pt at text scale 1.0 (mockup v5)', (
        tester,
      ) async {
        await pump(tester, c);
        for (final r in ['pickup', 'destination']) {
          expect(
            tester.getSize(_key('route-picker-row-$r')).height,
            closeTo(48, 0.5),
            reason: r,
          );
        }
      });

      for (final scale in [1.3, 2.0]) {
        testWidgets('text scale $scale: no overflow, rows grow', (
          tester,
        ) async {
          await pump(tester, c, scale: scale, stops: const ['Hötorget 1']);
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(_key('route-picker-row-destination')).height,
            greaterThan(48),
          );
        });
      }

      testWidgets('every text style meets 4.5:1 on white', (tester) async {
        await pump(tester, c);
        final colours = <Color>{
          for (final t in tester.widgetList<Text>(find.byType(Text)))
            if (t.style?.color != null && t.style!.color!.a == 1)
              t.style!.color!,
        };
        final field = tester.widget<TextField>(
          _key('route-picker-field-${c.field}'),
        );
        colours
          ..add(field.style!.color!)
          ..add(field.decoration!.hintStyle!.color!);
        for (final colour in colours) {
          if (colour == Colors.white) continue; // the dark button label
          expect(
            _onWhite(colour),
            greaterThanOrEqualTo(4.5),
            reason: '$colour',
          );
        }
      });
    });
  }
}
