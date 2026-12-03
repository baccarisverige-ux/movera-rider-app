import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/styles/route_style.dart';

/// v0.18.169 screenshots for the owner (contract.json#riderTripRouteLine):
/// the Finding driver trip line after a reopen, from the trip view's
/// stored line, from the quote's kept line, and the fallback with
/// "Approximate route". The polylines painted are the ones the Finding map
/// gets ([styledRoute] with the Movera colours); the map tiles do not draw
/// in a test, so a plain background stands in.
/// Opt-in: `ROUTE_SHOTS=<dir> flutter test <this>`; CI writes no files.
/// route-eta-2026-12-01: every rider map screen, road line vs straight.
final String? _dir = Platform.environment['ROUTE_SHOTS'];

const _pickup = LatLng(59.3326, 18.0649); // Sergels torg
const _dropoff = LatLng(59.3143, 18.0735); // Medborgarplatsen

/// A sample road line in the shape of a Google answer (Sergels torg,
/// Skeppsbron, Slussen, Götgatan); Google is never called in a test.
const _road = <LatLng>[
  _pickup,
  LatLng(59.3312, 18.0662),
  LatLng(59.3293, 18.0671),
  LatLng(59.3270, 18.0705),
  LatLng(59.3246, 18.0739),
  LatLng(59.3217, 18.0746),
  LatLng(59.3197, 18.0724),
  LatLng(59.3181, 18.0716),
  LatLng(59.3161, 18.0722),
  _dropoff,
];

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.lines);
  final List<Polyline> lines;

  @override
  void paint(Canvas canvas, Size size) {
    const minLat = 59.3120,
        maxLat = 59.3350,
        minLng = 18.0560,
        maxLng = 18.0830;
    Offset at(LatLng p) => Offset(
      (p.longitude - minLng) / (maxLng - minLng) * size.width,
      (maxLat - p.latitude) / (maxLat - minLat) * size.height,
    );
    final ordered = [...lines]..sort((a, b) => a.zIndex.compareTo(b.zIndex));
    for (final line in ordered) {
      final path = Path()
        ..moveTo(at(line.points.first).dx, at(line.points.first).dy);
      for (final p in line.points.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = line.color
          ..strokeWidth = line.width.toDouble()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (lines.isEmpty) return;
    final points = lines.first.points;
    canvas.drawCircle(
      at(points.first),
      9,
      Paint()..color = RiderRouteStyle.moveraInk,
    );
    canvas.drawCircle(
      at(points.last),
      9,
      Paint()..color = RiderRouteStyle.moveraGreen,
    );
  }

  @override
  bool shouldRepaint(_LinesPainter old) => old.lines != lines;
}

Future<void> _fonts() async {
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium']) {
    roboto.addFont(bytes('/usr/share/fonts/opentype/inter/Inter-$w.otf'));
  }
  await roboto.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (_dir != null) await _fonts();
  });
  tearDownAll(() => L10n.use('en'));

  // Every rider map screen draws through resolvedRoutePolyline + styledRoute.
  const screens = {
    'select-ride': 'Välj resa',
    'finding': 'Söker förare',
    'waiting-for-driver': 'Föraren är på väg',
    'on-trip': 'På resan',
    'reservation': 'Bokad resa',
    'history': 'Resehistorik',
  };
  for (final entry in screens.entries) {
    for (final kind in ['road', 'straight']) {
      testWidgets('${entry.key} $kind (sv)', (tester) async {
        L10n.use('sv');
        final points = kind == 'road' ? _road : const [_pickup, _dropoff];
        final lines = styledRoute(
          resolvedRoutePolyline(
            id: 'route',
            points: points,
            color: RiderRouteStyle.moveraGreen,
          ),
          casing: RiderRouteStyle.moveraInk,
          colorAt: RiderRouteStyle.moveraAt,
        ).toList();
        // The rule: a road line is drawn, a straight 2-point line never.
        if (kind == 'road') {
          expect(lines, isNotEmpty);
          expect(lines.every((l) => l.points.length >= 2), isTrue);
        } else {
          expect(lines, isEmpty);
        }
        final now = DateTime.utc(2026, 12, 1, 12);
        final eta = DriverEta.fromFix(
          latitude: _pickup.latitude,
          longitude: _pickup.longitude,
          pickupLat: _dropoff.latitude,
          pickupLng: _dropoff.longitude,
          locationAt: now,
          now: now,
          etaSeconds: 420,
          serverEtaAt: now.subtract(const Duration(seconds: 20)),
        );
        expect(eta.seconds, 400, reason: 'the server ETA, aged');
        if (_dir == null) return;
        tester.view.physicalSize = const Size(390, 560);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(fontFamily: 'Roboto'),
              home: Scaffold(
                body: Stack(
                  children: [
                    const Positioned.fill(
                      child: ColoredBox(color: Color(0xFFEEF1EC)),
                    ),
                    Positioned.fill(
                      child: CustomPaint(painter: _LinesPainter(lines)),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        color: Colors.white,
                        child: Text(
                          '${entry.value}\n'
                          '${kind == 'road' ? 'Vägrutt från servern (${_road.length} punkter)' : 'Rak linje (2 punkter): ritas inte'}\n'
                          '${entry.key == 'waiting-for-driver' ? eta.headline() : ''}',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final render =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await render.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_dir/rider-${entry.key}-$kind-sv.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
      });
    }
  }
}
