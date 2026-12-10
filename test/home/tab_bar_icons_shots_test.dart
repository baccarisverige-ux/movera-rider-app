import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// TAB-BAR-ICONS (owner approved 2026-12-10, Rules
/// plan/screens-job1/real/apple_tab_all_selected_v8.png): thin black
/// outlines, the selected tab filled #0A84FF with a blue label. Real fonts, 402x874 (today's bar;
/// the iOS 26 system bar is a UiKitView, not drawn in Flutter tests).
/// Opt-in, with the environment variables TABBAR_SHOTS (output folder)
/// and TABBAR_TAG (before or after); skipped otherwise, so CI never
/// writes files.
final String? _dir = Platform.environment['TABBAR_SHOTS'];
final String _tag = Platform.environment['TABBAR_TAG'] ?? 'after';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocationRepository.noteSessionFix(const GeoPoint(59.3293, 18.0686));
    CustomGoogleMap.debugMounted.clear();
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });
  tearDown(() {
    LocationRepository.debugForgetSessionFix();
    CustomGoogleMap.debugMounted.clear();
  });

  for (final (tab, label) in const [
    ('home', null),
    ('payment', 'Payment'),
    ('activity', 'Activity'),
    ('account', 'Account'),
  ]) {
    testWidgets('402x874 $tab ($_tag)', skip: _dir == null, (t) async {
      await t.runAsync(loadDeferredScreens);
      // The map and the iOS 26 bar are UiKitViews: no platform side in
      // tests (they are not in the pictures either).
      final onError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exception is MissingPluginException) return;
        onError?.call(details);
      };
      addTearDown(() => FlutterError.onError = onError);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      debugDisableShadows = false;
      t.view.physicalSize = const Size(402, 874);
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(top: 62, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MoveraScreenUtilInit(
            builder: (_, __) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(fontFamily: 'Roboto'),
              navigatorKey: moveraNavigatorKey,
              home: const Home(),
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final bar = find.byKey(const ValueKey('home-tab-bar-surface'));
      if (label != null) {
        await t.tap(find.descendant(of: bar, matching: find.text(label)));
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 50));
        }
      }
      final images = [
        for (final e in find.byType(Image).evaluate())
          ((e.widget as Image).image, e),
      ];
      await t.runAsync(() async {
        for (final (image, context) in images) {
          try {
            await precacheImage(image, context);
          } catch (_) {}
        }
      });
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      final rect = t.getRect(bar.first);
      final render =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await t.runAsync(() async {
        for (final ratio in [3.0, 2.0]) {
          final image = await render.toImage(pixelRatio: ratio);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final suffix = ratio == 3 ? '' : '@2x-full';
          File('$_dir/$_tag/$tab-402x874$suffix.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        }
        File('$_dir/$_tag/$tab-bar-rect.json').writeAsStringSync(
          jsonEncode({
            'left': rect.left,
            'top': rect.top,
            'width': rect.width,
            'height': rect.height,
          }),
        );
      });
      debugDisableShadows = true;
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 10));
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
