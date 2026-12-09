import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// CHOOSE-MAP-KEYBOARD-DOWN-ONLY pictures for Fable (2026-12-08): keyboard
/// up (no bar, white; keyboard drawn grey) and keyboard down (white bar with
/// the top line), small + big phone, iOS + Android, normal + large text.
/// Opt-in: `MAPDOWN_SHOTS=<dir> flutter test <this>`; skipped in CI.
final String? _dir = Platform.environment['MAPDOWN_SHOTS'];

Future<void> _fonts() async {
  final root = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData b(String p) => ByteData.sublistView(File(p).readAsBytesSync());
  const inter = '/usr/share/fonts/opentype/inter/Inter-';
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    roboto.addFont(Future.value(b('$inter$w.otf')));
  }
  await roboto.load();
  for (final (f, w) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
  ]) {
    await (FontLoader(f)..addFont(Future.value(b('$inter$w.otf')))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          b(
            '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await _fonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final (size, w, h, safe, kb) in [
    ('small', 320.0, 568.0, 0.0, 216.0),
    ('big', 430.0, 932.0, 34.0, 336.0),
  ]) {
    for (final os in [TargetPlatform.iOS, TargetPlatform.android]) {
      for (final scale in [1.0, 1.5]) {
        for (final up in [true, false]) {
          final name =
              'mapdown-$size-${os.name}-text$scale-'
              '${up ? 'keyboard-up' : 'keyboard-down'}';
          testWidgets(name, skip: _dir == null, (t) async {
            final key = GlobalKey();
            t.view.physicalSize = Size(w * 2, h * 2);
            t.view.devicePixelRatio = 2;
            t.view.padding = FakeViewPadding(bottom: safe * 2);
            t.view.viewInsets = FakeViewPadding(bottom: up ? kb * 2 : 0);
            addTearDown(t.view.reset);
            await t.pumpWidget(
              MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ThemeData(platform: os),
                builder: (context, child) {
                  final k = MediaQuery.viewInsetsOf(context).bottom;
                  return MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: RepaintBoundary(
                      key: key,
                      child: Stack(
                        children: [
                          child!,
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: k,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xFFD1D4D9),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(math.min(26, k)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                home: RoutePickerPage(
                  pickupAddress: 'Sergels torg 1',
                  destinationAddress: '',
                  stops: const [],
                  stopsSupported: true,
                  initialField: 'destination',
                  capture: EarlyInputCapture(),
                  here: const GeoPoint(59.33, 18.06),
                  homeAddress: null,
                  workAddress: null,
                  recent: const [],
                  onPickOnMap: ({required pickup, required address}) async =>
                      null,
                  onFinish: (_) async => null,
                ),
              ),
            );
            await t.pumpAndSettle();
            final bar = find.byKey(const ValueKey('route-picker-map-bar'));
            expect(bar, up ? findsNothing : findsOneWidget);
            final r =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await t.runAsync(() async {
              final img = await r.toImage(pixelRatio: 2);
              final png = await img.toByteData(format: ui.ImageByteFormat.png);
              File('$_dir/$name.png')
                ..createSync(recursive: true)
                ..writeAsBytesSync(png!.buffer.asUint8List());
            });
          });
        }
      }
    }
  }
}
