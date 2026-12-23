// Point 18, Home: the logo stands on the sheet in every frame.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/logo_probe.dart';

class _Gps extends GeolocatorPlatform {
  final live = StreamController<Position>.broadcast();
  Position get position => Position(
    latitude: 59.3293,
    longitude: 18.0686,
    timestamp: DateTime(2026, 12, 15, 12),
    accuracy: 4,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => position;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => position;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      live.stream;
}

/// The SDK's logo corner and the padded centre, from the real padding.
Widget _map(BuildContext context) {
  final map = context.widget as CustomGoogleMap;
  final live = map.livePadding;
  if (live == null) return _padded(map.padding);
  return ValueListenableBuilder<EdgeInsets>(
    valueListenable: live,
    builder: (_, pad, _) => _padded(pad),
  );
}

Widget _padded(EdgeInsets pad) {
  return Stack(
    children: [
      const Positioned.fill(child: ColoredBox(color: Color(0xFFE9EEF1))),
      Positioned(
        left: pad.left,
        right: pad.right,
        top: pad.top,
        bottom: pad.bottom,
        child: const SizedBox.expand(key: ValueKey('padded-map')),
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GeolocatorPlatform original;
  setUp(() {
    LocationRepository.debugForgetSessionFix();
    original = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Gps();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(() => GeolocatorPlatform.instance = original);

  // Owner 2026-12-22: the logo "must move with the sheet like smoothly, like
  // it's one part". Frame by frame (60 a second): the logo's corner (the
  // padded map's lower edge, from the real padding and the real map place)
  // against the sheet's top edge. It measures what the app ASKS for; how
  // fast Google's map draws it is not measured here.
  for (final (size, language) in const [
    (Size(390, 844), 'en'),
    (Size(390, 844), 'sv'),
    (Size(390, 844), 'fr'),
    (Size(320, 568), 'en'),
    (Size(320, 568), 'sv'),
    (Size(320, 568), 'fr'),
  ]) {
    testWidgets('point 18: the logo stays on the sheet edge and beside the '
        'promotion tab in every frame, $size $language', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      CustomGoogleMap.debugStandIn = _map;
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
      t.view.viewPadding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, __) => MaterialApp(
            navigatorKey: moveraNavigatorKey,
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Home(),
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final sheet = find.byKey(const ValueKey('home-sheet-surface'));
      final lefts = <double>[];
      final padded = find.byKey(const ValueKey('padded-map'));
      final box = find.byKey(const ValueKey('home-map-layer'));

      /// The tab never moves. The logo stands at its own place at the left
      /// (owner 2026-12-23) and gives way to the right only where the sheet
      /// brings it as high as the tab.
      void beside(Rect logoCorner) {
        final tab = PromoTab.place.value;
        expect(tab.right, greaterThan(20), reason: 'the tab is there');
        final bottom = logoCorner.bottom - LogoOverSheet.ownUnder;
        final at = freeOfCard(
          Rect.fromLTRB(
            logoCorner.left,
            bottom - LogoOverSheet.logoHeight,
            logoCorner.left + LogoOverSheet.logoWidth,
            bottom,
          ),
          tab,
          t.getRect(sheet).top,
        );
        if (at == null) {
          expect(logoCorner.left, 0, reason: 'the sheet hides the tab');
        } else {
          expect(
            at.free,
            greaterThanOrEqualTo(leastFree(at)),
            reason: 'free space round the tab: $logoCorner, $tab',
          );
        }
        lefts.add(logoCorner.left);
        expect(logoCorner.center.dx, closeTo(size.width / 2, 0.01));
      }

      double sheetTop() => t.getRect(sheet).top;
      final trace = StringBuffer(
        'move,frame,ms,sheet_top,logo_corner,gap,padding_bottom,map_centre\n',
      );
      final worst = <String, double>{};
      var move = '';
      var frame = 0;
      void read() {
        final p = t.getRect(padded);
        final top = sheetTop();
        // Above 0: the logo floats over the sheet; below 0: the sheet covers
        // the logo.
        final gap = top - LogoOverSheet.under - p.bottom;
        beside(p);
        trace.writeln(
          '$move,$frame,${(frame * 1000 / 60).round()},'
          '${top.toStringAsFixed(1)},${p.bottom.toStringAsFixed(1)},'
          '${gap.toStringAsFixed(1)},'
          '${(t.getRect(box).bottom - p.bottom).toStringAsFixed(1)},'
          '${p.center.dy.toStringAsFixed(1)}',
        );
        if (gap.abs() > (worst[move] ?? 0).abs()) worst[move] = gap;
        frame++;
      }

      const step = Duration(microseconds: 16667);
      Future<void> slide(String name, double by) async {
        move = name;
        frame = 0;
        final r = t.getRect(sheet);
        final g = await t.startGesture(Offset(r.left + 30, r.top + 12));
        read();
        const parts = 12;
        for (var i = 0; i < parts; i++) {
          await g.moveBy(Offset(0, by / parts), timeStamp: step * (i + 1));
          await t.pump(step);
          read();
        }
        await g.up(timeStamp: step * (parts + 1));
        for (var i = 0; i < 90; i++) {
          await t.pump(step);
          read();
        }
      }

      // To LOW first, as the rider flings it down.
      final start = t.getRect(sheet);
      await t.flingFrom(
        Offset(start.left + 30, start.top + 12),
        const Offset(0, 80),
        2000,
      );
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final low = sheetTop();
      read();
      expect(lefts.single, 0, reason: 'sheet down: its own place');
      await slide('LOW to MIDDLE', -120);
      final middle = sheetTop();
      await slide('MIDDLE to FULL', -160);
      final full = sheetTop();
      await slide('FULL to MIDDLE', 160);
      await slide('MIDDLE to LOW', 120);
      final end = sheetTop();
      expect(lefts.last, 0, reason: 'and back');
      final out = Platform.environment['LOGO_TRACE'];
      if (out != null) File(out).writeAsStringSync(trace.toString());
      debugPrint('stops: LOW $low MIDDLE $middle FULL $full; worst: $worst');

      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 30));
      debugDefaultTargetPlatformOverride = null;
      CustomGoogleMap.debugStandIn = null;

      // The slides really went there and back.
      expect(middle, lessThan(low - (size.height < 600 ? 40 : 50)));
      expect(full, lessThan(middle - 50));
      expect(end, closeTo(low, 1.5));
      expect(
        worst.values
            .map((g) => g.abs())
            .fold<double>(0, (a, b) => a > b ? a : b),
        lessThanOrEqualTo(1.0),
        reason: 'the logo leaves the sheet edge: $worst',
      );
    });
  }
}
