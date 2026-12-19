// L-RIDER-QA-LIVE-HOMEMAP: on the web the Google map is a page element
// that is only created when Flutter paints its platform view. Home waits
// unseen (opacity 0, which paints nothing) for its sheet to stand at LOW
// (owner TestFlight 2026-12-10, [Home.hideUntilLow]). When Maps JavaScript
// is already loaded at start (the fast start of #636: a returning rider),
// Home built its map during that wait, unpainted, and the map was never
// created: Home showed with a blank map ("Route: Home map: expected map
// owner home, got none").
//
// On the web Home therefore builds its map in the frame it is shown, as a
// first visit already does (Maps JavaScript arrives after the reveal), and
// the map is painted in that frame. Until then the locating surface stands
// in its place, unseen like the rest of Home. iPhone and Android build the
// map while Home is unseen, exactly as before (Fable P2 2026-12-18).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PaintProbe extends CustomPainter {
  _PaintProbe(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(covariant _PaintProbe oldDelegate) => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const size = Size(402, 874);
  const probeKey = ValueKey('home-map-paint-probe');
  final shown = find.byKey(const ValueKey('home-until-low'));
  final map = find.byKey(probeKey);
  final locating = find.byKey(const ValueKey('home-map-locating'));
  var painted = 0;

  setUp(() {
    Home.opensAtLow = true;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
    // A returning rider: the position is known at start, so Home could
    // build its map at once, before the sheet stands at LOW.
    StartWarmup.debugReset();
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    painted = 0;
    CustomGoogleMap.debugStandIn = (_) => CustomPaint(
      key: probeKey,
      painter: _PaintProbe(() => painted++),
      child: const SizedBox.expand(),
    );
  });
  tearDown(() {
    homeBuildsMapAtReveal = kIsWeb;
    CustomGoogleMap.debugStandIn = null;
    LocationRepository.debugForgetSessionFix();
    AppScope.instance.promotion.value = null;
    Home.opensAtLow = false;
  });

  Future<void> start(WidgetTester t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  }

  double opacity(WidgetTester t) =>
      shown.evaluate().isEmpty ? 0 : t.widget<Opacity>(shown).opacity;

  /// Per 16 ms frame up to 2 s: Home's opacity, map built, map painted.
  Future<List<({int ms, double opacity, bool built, int paints})>> frames(
    WidgetTester t,
  ) async {
    final out = <({int ms, double opacity, bool built, int paints})>[];
    for (var ms = 0; ms <= 2000; ms += 16) {
      if (ms > 0) await t.pump(const Duration(milliseconds: 16));
      out.add((
        ms: ms,
        opacity: opacity(t),
        built: map.evaluate().isNotEmpty,
        paints: painted,
      ));
    }
    return out;
  }

  testWidgets('web: while Home is unseen its map is not built (the locating '
      'surface, unseen, stands in); it is built and painted in the frame '
      'Home is shown', (t) async {
    homeBuildsMapAtReveal = true;
    await start(t);
    var sawLocating = false;
    final seen = <({int ms, double opacity, bool built, int paints})>[];
    for (var ms = 0; ms <= 2000; ms += 16) {
      if (ms > 0) await t.pump(const Duration(milliseconds: 16));
      final o = opacity(t);
      if (o == 0 && locating.evaluate().isNotEmpty) sawLocating = true;
      seen.add((
        ms: ms,
        opacity: o,
        built: map.evaluate().isNotEmpty,
        paints: painted,
      ));
    }
    final hidden = seen.where((f) => f.opacity == 0).toList();
    final firstShown = seen.firstWhere((f) => f.opacity == 1);
    expect(hidden, isNotEmpty);
    for (final f in hidden) {
      expect(f.built, isFalse, reason: 'no map while unseen (${f.ms} ms)');
    }
    expect(sawLocating, isTrue, reason: 'the locating surface stands in');
    expect(firstShown.built, isTrue, reason: 'built in the reveal frame');
    expect(firstShown.paints, greaterThan(0), reason: 'and painted there');
    expect(
      firstShown.ms,
      lessThan(Home.lowRevealTimeout.inMilliseconds),
      reason: 'the reveal is not delayed',
    );
    await unmount(t);
  });

  testWidgets('iPhone and Android: the map is built while Home is unseen, '
      'as before', (t) async {
    homeBuildsMapAtReveal = false;
    await start(t);
    final seen = await frames(t);
    expect(
      seen.any((f) => f.opacity == 0 && f.built),
      isTrue,
      reason: 'built before the reveal (unchanged)',
    );
    expect(seen.last.opacity, 1);
    expect(seen.last.built, isTrue);
    await unmount(t);
  });

  test('building the map at the reveal is the web default only', () {
    homeBuildsMapAtReveal = kIsWeb;
    expect(homeBuildsMapAtReveal, kIsWeb);
  });
}
