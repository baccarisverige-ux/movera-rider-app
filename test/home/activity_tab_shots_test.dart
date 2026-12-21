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

/// ACTIVITY-TAB pictures for the owner (today's bar; the iOS 26 system bar
/// is a UiKitView and is not drawn in Flutter tests). Opt-in:
/// `ACTIVITY_SHOTS=<dir> flutter test <this>`; skipped otherwise, so CI
/// never writes files.
final String? _dir = Platform.environment['ACTIVITY_SHOTS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final inter = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(
      Future.value(bytes('/usr/share/fonts/opentype/inter/Inter-$w.otf')),
    );
  }
  await inter.load();
  // Owner 2026-12-21: the app's own Inter family (pubspec.yaml fonts).
  await loadAppInter();
  // The page's GoogleFonts.poppins texts: Inter under Poppins' names (no
  // network in tests).
  for (final (fam, w) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_400', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
    ('Poppins_800', 'Bold'),
  ]) {
    await (FontLoader(fam)..addFont(
          Future.value(bytes('/usr/share/fonts/opentype/inter/Inter-$w.otf')),
        ))
        .load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/'
            'MaterialIcons-Regular.otf',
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

  for (final (name, size, top, bottom) in const [
    ('390x844', Size(390, 844), 47.0, 34.0),
    ('320x568', Size(320, 568), 20.0, 0.0),
  ]) {
    for (final tab in ['home', 'activity', 'account']) {
      testWidgets('picture $name $tab', skip: _dir == null, (t) async {
        await t.runAsync(loadDeferredScreens);
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        debugDisableShadows = false;
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        t.view.padding = FakeViewPadding(top: top, bottom: bottom);
        t.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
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
        if (tab != 'home') {
          await t.tap(
            find.descendant(
              of: bar,
              matching: find.text(tab == 'activity' ? 'Activity' : 'Account'),
            ),
          );
          for (var i = 0; i < 20; i++) {
            await t.pump(const Duration(milliseconds: 50));
          }
        }
        final render =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await render.toImage(pixelRatio: 3);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_dir/activity-tab-$name-$tab.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
        debugDisableShadows = true;
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 10));
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
