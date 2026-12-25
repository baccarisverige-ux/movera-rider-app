// Point 18, Home (owner 2026-12-23: tab and card stay as they are, the logo
// makes room): the promotion card, closed, opening, open and closing, never
// comes within 10 points of Google's logo, at any height of the sheet.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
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

import '../fixtures/fake_maps_platform.dart';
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

  const step = Duration(microseconds: 16667);

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    for (final size in const [Size(390, 844), Size(402, 874), Size(320, 568)]) {
      for (final language in ['en', 'sv', 'fr']) {
        testWidgets('point 18: the promotion card never comes near the logo: '
            '${platform.name} $size $language', (t) async {
          debugDefaultTargetPlatformOverride = platform;
          final previous = GoogleMapsFlutterPlatform.instance;
          final maps = FakeMapsPlatform();
          GoogleMapsFlutterPlatform.instance = maps;
          CustomGoogleMap.debugWaitForMaps = false;
          t.view.physicalSize = size * 2;
          t.view.devicePixelRatio = 2;
          t.view.padding = const FakeViewPadding(top: 47 * 2, bottom: 34 * 2);
          t.view.viewPadding = const FakeViewPadding(
            top: 47 * 2,
            bottom: 34 * 2,
          );
          addTearDown(t.view.reset);
          await t.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, _) => MaterialApp(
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
          final probe = LogoProbe(t, maps);
          final tab = find.byKey(const ValueKey('promo-tab'));
          final state = t.state<PromoTabState>(find.byType(PromoTab));
          var least = double.infinity;
          var jump = 0.0;
          Rect? before;
          Rect card() {
            final box = t.renderObject<RenderBox>(
              find
                  .descendant(of: tab, matching: find.byType(GestureDetector))
                  .first,
            );
            final corners = [
              for (final p in [
                Offset.zero,
                Offset(box.size.width, 0),
                Offset(0, box.size.height),
                Offset(box.size.width, box.size.height),
              ])
                box.localToGlobal(p),
            ];
            return corners.fold(
              Rect.fromPoints(corners.first, corners.first),
              (r, p) => r.expandToInclude(Rect.fromPoints(p, p)),
            );
          }

          void read(String at) {
            final p = probe.padding.deflateRect(probe.box);
            expect(p.center.dx, closeTo(size.width / 2, 0.01), reason: at);
            final bottom = p.bottom - LogoOverSheet.ownUnder;
            final logo = Rect.fromLTRB(
              p.left + LogoOverSheet.ownLeft,
              bottom - LogoOverSheet.logoHeight,
              p.left + LogoOverSheet.ownLeft + LogoOverSheet.logoWidth,
              bottom,
            );
            expect(logo.right, lessThanOrEqualTo(size.width), reason: at);
            // Never under the sheet.
            expect(
              logo.bottom,
              lessThanOrEqualTo(t.getRect(sheet).top + 1),
              reason: at,
            );
            final c = card();
            final at0 = freeOfCard(logo, c, t.getRect(sheet).top);
            if (at0 != null) {
              if (!at0.coming && at0.free < least) least = at0.free;
              expect(
                at0.free,
                greaterThanOrEqualTo(leastFree(at0)),
                reason: '$at: logo $logo card $c open ${state.openness}',
              );
            }
            final was = before;
            if (was != null) {
              final d = (logo.topLeft - was.topLeft).distance;
              if (d > jump && !at.startsWith('slide')) jump = d;
            }
            before = logo;
          }

          Future<void> frames(String at, int n) async {
            for (var i = 0; i < n; i++) {
              await t.pump(step);
              read('$at, frame $i');
            }
          }

          Future<void> openAndClose(String at) async {
            await t.tapAt(Offset(12, card().center.dy), pointer: 7);
            before = null;
            await frames('$at, opening', 40);
            expect(state.openness, greaterThan(0.95), reason: 'it opened');
            await frames('$at, open and closing', 190);
            expect(state.openness, lessThan(0.05), reason: 'it closed');
          }

          // Held at every height between LOW and the card's middle.
          final from = t.getRect(sheet);
          await t.flingFrom(
            Offset(from.left + 30, from.top + 12),
            const Offset(0, 80),
            2000,
          );
          await frames('to LOW', 90);
          final low = t.getRect(sheet).top;
          final grip = await t.startGesture(
            Offset(t.getRect(sheet).left + 30, low + 12),
          );
          await openAndClose('LOW');
          final end = card().center.dy + 16;
          for (var y = low; y > end; y -= 24) {
            await grip.moveBy(const Offset(0, -24));
            await frames('to $y', 2);
            if (t.getRect(sheet).top < end) break;
            await openAndClose('sheet at ${t.getRect(sheet).top}');
          }
          await grip.up();
          await frames('to a stop', 60);

          // The sheet goes up and down while the card is open.
          Future<void> slide(double by) async {
            final r = t.getRect(sheet);
            final g = await t.startGesture(Offset(r.left + 30, r.top + 12));
            for (var i = 0; i < 24; i++) {
              await g.moveBy(Offset(0, by / 24));
              await t.pump(step);
              read('slide $by, $i');
            }
            await g.up();
            await frames('slide $by, after', 50);
          }

          await slide(low - t.getRect(sheet).top + 20);
          await t.tapAt(Offset(12, card().center.dy));
          await frames('open at LOW', 36);
          before = null;
          await slide(-300);
          await slide(300);
          await frames('rest', 60);
          debugPrint('least $least, longest step in a frame $jump');

          await t.pumpWidget(const SizedBox.shrink());
          await t.pump(const Duration(seconds: 30));
          debugDefaultTargetPlatformOverride = null;
          GoogleMapsFlutterPlatform.instance = previous;
          CustomGoogleMap.debugWaitForMaps = null;
        });
      }
    }
  }

  // Owner 2026-12-23: with the sheet down the logo stands "on his exact
  // location as before", whatever the card does: left 5 and 6 over the
  // sheet on the iPhone (before the tab made it give way: the same). The
  // card itself is 12 lower than the middle of the screen.
  for (final (name, platform, web) in [
    ('iPhone', TargetPlatform.iOS, false),
    ('Android', TargetPlatform.android, false),
    ('web', TargetPlatform.iOS, true),
  ]) {
    for (final size in const [
      Size(320, 568),
      Size(360, 640),
      Size(375, 667),
      Size(390, 844),
      Size(402, 874),
      Size(430, 932),
    ]) {
      // The lowest place of the tab, and where it starts (owner 2026-12-25).
      for (final lift in [0.0, null]) {
        testWidgets('sheet down, the card opens and closes: the logo does not '
            'move; past the tab nothing touches it: $name $size '
            '${lift == null ? 'at its start' : 'lowest'}', (t) async {
          debugDefaultTargetPlatformOverride = platform;
          LogoOverSheet.web = web;
          PromoTab.sessionLift = lift;
          final previous = GoogleMapsFlutterPlatform.instance;
          final maps = FakeMapsPlatform();
          GoogleMapsFlutterPlatform.instance = maps;
          CustomGoogleMap.debugWaitForMaps = false;
          // A phone with a home button has no bar at the bottom.
          final bar = size.height > 700;
          t.view.physicalSize = size * 2;
          t.view.devicePixelRatio = 2;
          t.view.padding = bar
              ? const FakeViewPadding(top: 47 * 2, bottom: 34 * 2)
              : const FakeViewPadding(top: 20 * 2);
          t.view.viewPadding = t.view.padding;
          addTearDown(t.view.reset);
          await t.pumpWidget(
            MoveraScreenUtilInit(
              builder: (_, _) => MaterialApp(
                navigatorKey: moveraNavigatorKey,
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
          final probe = LogoProbe(t, maps);
          final state = t.state<PromoTabState>(find.byType(PromoTab));
          Rect logo() {
            final p = probe.padding.deflateRect(probe.box);
            final bottom = p.bottom - LogoOverSheet.ownUnder;
            return Rect.fromLTRB(
              p.left + LogoOverSheet.ownLeft,
              bottom - LogoOverSheet.logoHeight,
              p.left + LogoOverSheet.ownLeft + LogoOverSheet.logoWidth,
              bottom,
            );
          }

          double free() {
            final (l, c) = (logo(), PromoTab.place.value);
            return [
              l.left - c.right,
              c.top - l.bottom,
              l.top - c.bottom,
            ].reduce((a, b) => a > b ? a : b);
          }

          // Down, as low as the sheet stands.
          final open = t.getRect(sheet);
          await t.flingFrom(
            Offset(open.left + 30, open.top + 12),
            const Offset(0, 80),
            2000,
          );
          for (var i = 0; i < 90; i++) {
            await t.pump(step);
          }
          final rest = logo();
          final gap = t.getRect(sheet).top - rest.bottom;
          final tab = PromoTab.place.value;
          expect(rest.left, LogoOverSheet.ownLeft);
          expect(
            gap,
            closeTo(LogoOverSheet.under + LogoOverSheet.ownUnder, 0.6),
          );
          if (name == 'iPhone') {
            expect(rest.left, 5);
            expect(gap, closeTo(6, 0.6));
          }
          var least = free();
          await t.tapAt(Offset(12, tab.center.dy));
          var lowest = tab.bottom;
          for (var i = 0; i < 230; i++) {
            await t.pump(step);
            expect(logo(), rest, reason: 'frame $i, open ${state.openness}');
            if (free() < least) least = free();
            if (i == 60) lowest = PromoTab.place.value.bottom;
          }
          expect(state.maxOpenness, greaterThan(0.95));
          expect(state.openness, lessThan(0.05));
          debugPrint(
            'HOME $name ${size.width.round()}x${size.height.round()}: sheet '
            '${t.getRect(sheet).top.toStringAsFixed(1)}, logo left '
            '${rest.left} gap ${gap.toStringAsFixed(1)}, tab lower by '
            '${(tab.center.dy - size.height / 2).toStringAsFixed(1)}, open card '
            'ends ${(rest.top - lowest).toStringAsFixed(1)} above the logo, '
            'least free ${least.toStringAsFixed(1)}',
          );
          expect(least, greaterThanOrEqualTo(LogoOverSheet.around - 0.6));

          // Up past the tab and down again: eased, never touching.
          final from = t.getRect(sheet);
          final g = await t.startGesture(Offset(from.left + 30, from.top + 12));
          var before = logo();
          var sheetTop = from.top;
          for (final way in [-1, 1]) {
            for (var i = 0; i < 100; i++) {
              await g.moveBy(Offset(0, way * 4.0));
              await t.pump(step);
              final now = logo();
              final seen = freeOfCard(
                now,
                PromoTab.place.value,
                t.getRect(sheet).top,
              );
              if (seen == null) {
                expect(now.left, LogoOverSheet.ownLeft, reason: 'tab hidden');
              } else {
                expect(seen.free, greaterThanOrEqualTo(leastFree(seen)));
              }
              // No jump: it goes with the sheet's own way (shortest where
              // the tab comes out of the sheet).
              final top = t.getRect(sheet).top;
              expect(
                (now.left - before.left).abs(),
                lessThanOrEqualTo((top - sheetTop).abs() * 16 + 0.5),
              );
              sheetTop = top;
              before = now;
            }
          }
          await g.up();
          for (var i = 0; i < 60; i++) {
            await t.pump(step);
          }
          expect(logo().left, LogoOverSheet.ownLeft);
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump(const Duration(seconds: 30));
          debugDefaultTargetPlatformOverride = null;
          LogoOverSheet.web = false;
          GoogleMapsFlutterPlatform.instance = previous;
          CustomGoogleMap.debugWaitForMaps = null;
        });
      }
    }
  }
}
