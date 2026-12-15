// Owner 2026-12-14: real screenshots of Set pickup (button states, layers),
// opt-in: SET_PICKUP_SHOTS=1 flutter test test/mockups/set_pickup_button_shots_test.dart
// writes them to test/mockups/shots2x/ (2x). The map is the test stand-in.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

final _shotKey = GlobalKey();
const _start = LatLng(59.3326, 18.0649);
const _degPerMeter = 1 / 111195.08;
const _fonts = '/tmp/claude-0/s/018847494551/scratchpad/fonts';

class _Geo extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Future.value('Vasagatan 10');
}

/// Map stand-in: a light street grid and the circle (as the real map draws
/// it from CustomGoogleMap.circles), placed from the pin's screen point.
Offset? pinPoint;
double pinNorth = 0, centreNorth = 0;
int radius = 300;

class _Map extends CustomPainter {
  _Map(this.satellite);
  final bool satellite;
  @override
  void paint(Canvas canvas, Size size) {
    if (satellite) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF3E4A3D),
      );
      final rnd = math.Random(7);
      for (var i = 0; i < 160; i++) {
        final g = 60 + rnd.nextInt(60);
        canvas.drawRect(
          Rect.fromLTWH(
            rnd.nextDouble() * size.width,
            rnd.nextDouble() * size.height,
            20 + rnd.nextDouble() * 50,
            16 + rnd.nextDouble() * 40,
          ),
          Paint()..color = Color.fromARGB(255, g + 10, g + 8, g),
        );
      }
    } else {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFEDF0F2),
      );
    }
    final road = Paint()
      ..color = satellite ? const Color(0xCCB9B4A8) : Colors.white
      ..strokeWidth = 14;
    final small = Paint()
      ..color = satellite ? const Color(0x99B9B4A8) : Colors.white
      ..strokeWidth = 6;
    for (var x = -40.0; x < size.width; x += 130) {
      canvas.drawLine(Offset(x, 0), Offset(x + 60, size.height), road);
    }
    for (var y = 30.0; y < size.height; y += 110) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 30), small);
    }
    if (!satellite) {
      canvas.drawRect(
        const Rect.fromLTWH(250, 120, 120, 90),
        Paint()..color = const Color(0xFFD7EBD5),
      );
    }
    final p = pinPoint;
    if (p == null || radius == 0) return;
    final mPerPx =
        156543.03392 *
        math.cos(_start.latitude * math.pi / 180) /
        math.pow(2, 16.2);
    final c = p + Offset(0, (pinNorth - centreNorth) / mPerPx);
    final r = radius / mPerPx;
    // As set_pickup_circle.dart draws it on the real map.
    canvas.drawCircle(c, r, Paint()..color = const Color(0x0A11181D));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = satellite ? const Color(0xB3FFFFFF) : const Color(0x5911181D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Map old) => true;
}

Future<void> _loadFonts() async {
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_fonts/Poppins-$file.ttf')))).load();
  }
  final root = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The shots run on request only (SET_PICKUP_SHOTS, a folder holding the
  // Poppins files); otherwise there is nothing to load the fonts for.
  final shots = Platform.environment['SET_PICKUP_SHOTS'] != null;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (shots) await _loadFonts();
  });

  testWidgets('shots', skip: !shots, (tester) async {
    debugDisableShadows = false;
    L10n.use('en');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    CustomGoogleMap.debugStandIn = (context) => CustomPaint(
      painter: _Map(
        ((context as StatefulElement).widget as CustomGoogleMap).mapType ==
            MapType.hybrid,
      ),
      child: const SizedBox.expand(),
    );
    final answer = Completer<SetPickupFare?>();
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => SetPickupPage.open(
                  context,
                  initialPosition: _start,
                  initialAddress: 'Drottninggatan 1',
                  destinationAddress: 'Odenplan',
                  destinationPosition: const LatLng(59.3429, 18.0496),
                  ride: const SetPickupRide(
                    rideId: 'movera',
                    name: 'Movera',
                    image: 'movera',
                    seats: 4,
                    etaMin: 5,
                    tripMinutes: 12,
                    pickupMinutes: 5,
                  ),
                  fare: const SetPickupFare(
                    totalKr: 231,
                    currency: 'SEK',
                    quoteId: 'q1',
                    lockMeters: 300,
                  ),
                  payment: const SetPickupPayment(
                    brand: 'cash',
                    name: 'Cash',
                    detail: '',
                  ),
                  brandMark: (_) => const Icon(Icons.payments_outlined),
                  onRequote: (_) => answer.future,
                  geocoding: _Geo(),
                  holdOnConfirm: true,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final pinBox = tester.getRect(find.byKey(const ValueKey('set-pickup-pin')));
    pinPoint = pinBox.bottomCenter;

    Future<void> move(double meters) async {
      final m = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
      final o = m.initialPosition!;
      m.onCameraMoveStarted!();
      m.onCameraMove!(
        CameraPosition(
          target: LatLng(
            o.target.latitude + meters * _degPerMeter,
            o.target.longitude,
          ),
          zoom: o.zoom,
        ),
      );
      m.onCameraIdle!();
      pinNorth = meters;
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await precacheShownImages(tester);
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      n++;
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_shotKey),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory('test/mockups/shots2x').createSync(recursive: true);
        File(
          'test/mockups/shots2x/${n.toString().padLeft(2, '0')}-$name.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    await shot('normal-confirm-and-pay');
    await move(100);
    await shot('inside-circle-100m-no-change');
    await move(400);
    await shot('calculating-dots-a');
    await tester.pump(const Duration(milliseconds: 400));
    await shot('calculating-dots-b');
    await tester.pump(const Duration(milliseconds: 400));
    await shot('calculating-dots-c');
    answer.complete(
      const SetPickupFare(
        totalKr: 245,
        currency: 'SEK',
        quoteId: 'q2',
        lockMeters: 300,
      ),
    );
    centreNorth = 400;
    await tester.pump();
    await shot('price-on-button-4s');
    await tester.pump(const Duration(seconds: 4));
    await shot('after-4s-confirm-and-pay');
    await tester.tap(find.byKey(const ValueKey('set-pickup-layers')));
    await tester.pump();
    await shot('satellite-view');
    await tester.tap(find.byKey(const ValueKey('set-pickup-layers')));
    await tester.pump();
    await shot('normal-view-again');
    await tester.tap(
      find.byKey(const ValueKey('set-pickup-confirm')),
      warnIfMissed: false,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot('tap-continues');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    debugDefaultTargetPlatformOverride = null;
    CustomGoogleMap.debugStandIn = null;
    debugDisableShadows = true;
  });
}
