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

/// SIMULATION frames for the owner (2026-12-06): the Choose on map bar on
/// a drawn grey keyboard block (rounded top corners, like iOS) that opens
/// 0 -> 300 -> 0 over 0.35 s each way. The real iOS keyboard shows only on
/// a phone. Opt-in: `MAPBAR_SHOTS=<dir> flutter test <this>`; skipped in CI.
final String? _dir = Platform.environment['MAPBAR_SHOTS'];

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

  testWidgets('owner simulation frames', skip: _dir == null, (t) async {
    final key = GlobalKey();
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    t.view.padding = const FakeViewPadding(bottom: 34 * 2);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) {
          final k = MediaQuery.viewInsetsOf(context).bottom;
          return RepaintBoundary(
            key: key,
            child: Stack(
              children: [
                child!,
                // Drawn keyboard: inside its frame, rounded top corners.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: k,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(3, 3, 3, 0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D4D9),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(math.min(26, k)),
                        ),
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  top: 400,
                  left: 0,
                  right: 0,
                  child: ColoredBox(
                    color: Color(0xCCFF3B30),
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Text(
                        'SIMULATION - keyboard drawn',
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 12,
                          color: Colors.white,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await t.pumpAndSettle();
    var n = 0;
    Future<void> shot(String name) async {
      final r =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await t.runAsync(() async {
        final img = await r.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_dir/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    Future<void> frame(double k) async {
      t.view.viewInsets = FakeViewPadding(bottom: k * 2);
      await t.pump();
      await shot('f${(n++).toString().padLeft(3, '0')}');
    }

    // 30 fps: hold, open 0.35 s, hold, close 0.35 s, hold.
    const curve = Curves.easeOutCubic; // close to the iOS keyboard curve
    for (var i = 0; i < 10; i++) {
      await frame(0);
    }
    await shot('closed');
    for (var i = 1; i <= 11; i++) {
      await frame(300 * curve.transform(i / 11));
    }
    for (var i = 0; i < 15; i++) {
      await frame(300);
    }
    await shot('open');
    for (var i = 1; i <= 11; i++) {
      await frame(300 * (1 - curve.transform(i / 11)));
    }
    for (var i = 0; i < 10; i++) {
      await frame(0);
    }
  });
}
