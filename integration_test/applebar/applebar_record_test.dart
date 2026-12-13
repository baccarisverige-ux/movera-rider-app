import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

import 'applebar_base_shots_test.dart';

/// APPLE-LIKE-TAB-FALLBACK (owner 2026-12-13 "Make very deep record"): Home
/// with the real iOS 26 UITabBar stays on screen while the workflow
/// (.github/workflows/applebar-record.yml) records the screen and taps the
/// bar with REAL touches (idb), so the system bubble animation is the true
/// one. The test only shows Home and waits for "record-done". Mockup
/// research only; not part of the unit suite; nothing is merged.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('APPLEBAR deep record (real touches)', (t) async {
    await NativeGlassTabBar.warmUp();
    // ignore: avoid_print
    print('APPLEBAR_SUPPORTED ${NativeGlassTabBar.supported}');
    GeolocatorPlatform.instance = ApplebarGeo();
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await applebarWait(t, 6000);
    final tmp = Directory.systemTemp.path;
    await File('$tmp/applebar_shot_record-ready').writeAsString('ready');
    // ignore: avoid_print
    print('APPLEBAR_RECORD_READY');
    final done = File('$tmp/applebar_ack_record-done');
    final end = DateTime.now().add(const Duration(minutes: 20));
    while (!done.existsSync() && DateTime.now().isBefore(end)) {
      await applebarWait(t, 500);
    }
    // ignore: avoid_print
    print('APPLEBAR_RECORD_DONE ${done.existsSync()}');
    expect(done.existsSync(), isTrue, reason: 'workflow never finished');
  });
}
