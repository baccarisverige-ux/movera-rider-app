// ignore_for_file: unused_element
// MOCKUP BRANCH ONLY. 793-PRICE mockups (Fable 2026-12-13): A = the
// price on Confirm, B = A plus a quiet "New price · was" line; updating and
// failed states. Run:
//   POPPINS=<dir> flutter test --update-goldens \
//     test/pickup/confirm_price_mockup_test.dart
// Original header of the copied harness:
// Review 2026-12-12 (793-PRICE): the confirm sheet (Option A) shows no
// price while it is the one the rider chose on Choose your ride. When the
// pin's new quote differs, one line "New price" shows the old price struck
// through and the new one, above Confirm (so with the sheet down as well as
// up), and a screen reader says it once. While the price is being updated
// Confirm does nothing; when the update fails the sheet says so (Try
// again) and Confirm waits for a fresh price. Booking sends the total and
// quote shown. The bag buttons are 44 pt tap targets.
//
// Screenshots (new price, sheet down and up) are opt-in (Poppins is not
// bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/pickup/confirm_sheet_a_price_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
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

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

class _MapStandIn extends CustomPainter {
  const _MapStandIn();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(-20, h * 0.18), Offset(w + 20, h * 0.30), road)
      ..drawLine(Offset(w * 0.30, -20), Offset(w * 0.42, h), road)
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road);
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

final String? _poppins = Platform.environment['POPPINS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', '400Regular'),
    ('Poppins_500', '500Medium'),
    ('Poppins_600', '600SemiBold'),
    ('Poppins_700', '700Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins_$file.ttf')))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The screen as Choose your ride opens it; [booked] gets what Confirm
/// hands back.
Future<void> _open(
  WidgetTester tester, {
  required Future<SetPickupFare?> Function(LatLng pin) onRequote,
  void Function(SetPickupResult? result)? booked,
  SetPickupFare chosen = const SetPickupFare(totalKr: 208),
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  CustomGoogleMap.debugStandIn = (_) =>
      const CustomPaint(painter: _MapStandIn(), child: SizedBox.expand());
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await SetPickupPage.open(
                context,
                initialPosition: const LatLng(59.3326, 18.0649),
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
                fare: chosen,
                payment: const SetPickupPayment(
                  brand: 'cash',
                  name: 'Cash',
                  detail: '',
                ),
                brandMark: (_) => const Icon(Icons.credit_card_rounded),
                onChangePayment: () async => null,
                onRequote: onRequote,
                showChangeCategory: true,
                geocoding: _SilentGeocoder(),
              );
              booked?.call(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.byKey(const ValueKey('set-pickup-confirm')), findsOneWidget);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 9));
  debugDefaultTargetPlatformOverride = null;
  CustomGoogleMap.debugStandIn = null;
}

/// The rider drags the map: it moves, then rests ([rest] = false leaves it
/// moving).
Future<void> _movePin(
  WidgetTester tester, {
  double north = 0.004,
  bool rest = true,
}) async {
  final map = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
  map.onCameraMoveStarted!();
  map.onCameraMove!(
    CameraPosition(target: LatLng(59.3326 + north, 18.0649), zoom: 16),
  );
  if (rest) map.onCameraIdle!();
  await tester.pump();
}

/// Taps Confirm and lets it finish (the address lookup it waits for never
/// answers here: Confirm waits [SetPickupPage.confirmWait] for it).
Future<void> _tapConfirm(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey('set-pickup-confirm')),
    warnIfMissed: false,
  );
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
  await _frames(tester, 40);
}

FilledButton _confirmButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.byKey(const ValueKey('set-pickup-confirm')),
);

/// On screen, not faded out and not covered (a tap there reaches it).
bool _visible(WidgetTester tester, Finder finder) {
  if (finder.evaluate().length != 1) return false;
  final faded = tester
      .widgetList<FadeTransition>(
        find.ancestor(of: finder, matching: find.byType(FadeTransition)),
      )
      .any((f) => f.opacity.value < 0.5);
  if (faded) return false;
  final rect = tester.getRect(finder);
  final screen = Offset.zero & tester.view.physicalSize;
  if (!screen.contains(rect.center)) return false;
  final hits = tester.hitTestOnBinding(rect.center);
  final box = tester.renderObject(finder);
  return hits.path.any((entry) => entry.target == box) ||
      hits.path.any(
        (entry) =>
            entry.target is RenderObject &&
            _isDescendant(entry.target as RenderObject, box),
      );
}

bool _isDescendant(RenderObject node, RenderObject ancestor) {
  RenderObject? current = node;
  while (current != null) {
    if (current == ancestor) return true;
    current = current.parent;
  }
  return false;
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  tearDown(() {
    L10n.use('en');
    SetPickupPage.mockPriceVariant = 'line';
  });

  for (final lang in ['en', 'sv', 'fr']) {
    for (final (size, scale, was, now) in [
      ('normal', 1.0, 208.0, 231.0),
      ('long_x1.3', 1.3, 1198.0, 1234.5),
    ]) {
      for (final frame in [
        'A_down',
        'A_up',
        'B_down',
        'B_up',
        'updating',
        'failed',
      ]) {
        testWidgets('mockup $lang $size $frame', skip: _poppins == null, (
          tester,
        ) async {
          debugDisableShadows = false;
          L10n.use(lang);
          SetPickupPage.mockPriceVariant = frame.startsWith('B') ? 'B' : 'A';
          final never = Completer<SetPickupFare?>();
          await _open(
            tester,
            chosen: SetPickupFare(totalKr: was),
            scale: scale,
            onRequote: (_) async {
              if (frame == 'updating') return never.future;
              if (frame == 'failed') return null;
              return SetPickupFare(totalKr: now);
            },
          );
          await _movePin(tester);
          await tester.pump();
          await tester.pump();
          if (frame.endsWith('up')) await _openSheet(tester);
          await precacheShownImages(tester);
          for (var i = 0; i < 20; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(SetPickupPage),
            matchesGoldenFile(
              '../../design/mockups/confirm_price/frames/'
              '${lang}_${size}_$frame.png',
            ),
          );
          await _close(tester);
          debugDisableShadows = true;
        });
      }
    }
  }
}
