import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';

/// APPLEBAR simulator proof, generic part: Home on the iOS simulator with
/// the real UITabBar. At each state it prints "APPLEBAR_SHOT name" and
/// waits, so the workflow (.github/workflows/applebar-sim-shots.yml) takes a
/// screenshot with simctl. It uses only what 4be92469 already had, so the
/// same file also runs on 4be92469 for the bar comparison. Not part of the
/// unit suite; run only by that workflow.
/// A phone with a precise fix and the permission already given, so no
/// iOS location dialog covers the app (a grant from simctl does not reach
/// an app that flutter test installs afterwards).
class ApplebarGeo extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async =>
      LocationAccuracyStatus.precise;
  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => _at;
  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => _at;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      Stream<Position>.value(_at);

  static final _at = Position(
    latitude: 59.196,
    longitude: 17.626,
    timestamp: DateTime.utc(2026, 12, 8),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

/// Tells the workflow to take a screenshot now: a marker file in the app's
/// own tmp folder (the workflow polls it; the test's printed log reaches
/// the runner only at the end).
Future<void> applebarMark(String name, {String Function()? state}) async {
  final tmp = Directory.systemTemp.path;
  // Fable C: the state is printed in the same frame the marker is written
  // (no pump in between).
  final at = DateTime.now();
  // ignore: avoid_print
  print('APPLEBAR_MARK $name t=${at.toIso8601String()} ${state?.call() ?? ''}');
  await File('$tmp/applebar_shot_$name').writeAsString(name);
  // Hold this state until the workflow has taken the picture (it writes
  // applebar_ack_<name> back). Run 48001833150: the first pictures came
  // more than 90 s after their marker (slow first simctl calls); the test
  // moved on, so "down" showed full and "full" showed Payment. Now it
  // waits up to 6 min and fails if no picture was taken (D: no wrong shot
  // is ever kept silently).
  final ack = File('$tmp/applebar_ack_$name');
  // HOME-LOW-STOP-TUCK (Fable): the SE runner takes minutes per picture;
  // a small phone waits up to 12 min (a wait on the runner, not a check).
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final small = view.physicalSize.height / view.devicePixelRatio < 700;
  final end = at.add(Duration(minutes: small ? 12 : 6));
  while (!ack.existsSync() && DateTime.now().isBefore(end)) {
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  final waited = DateTime.now().difference(at).inMilliseconds;
  // ignore: avoid_print
  print(
    'APPLEBAR_ACK $name ${ack.existsSync()} after ${waited}ms '
    '${state?.call() ?? ''}',
  );
  if (!ack.existsSync()) {
    throw StateError('APPLEBAR: no picture taken for $name');
  }
}

Future<void> applebarWait(WidgetTester t, int ms) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 50));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// A tap from the native bar, as UIKit sends it ("tap" on every view
/// channel; only the live view's handler answers).
Future<void> applebarNativeTap(int index) async {
  const codec = StandardMethodCodec();
  for (var id = 0; id < 50; id++) {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'movera/glass_tab_bar_$id',
          codec.encodeMethodCall(MethodCall('tap', index)),
          (_) {},
        );
  }
}

Future<void> applebarShots(
  WidgetTester t, {
  required Future<void> Function(String name) shot,
}) async {
  GeolocatorPlatform.instance = ApplebarGeo();
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, __) =>
          MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
    ),
  );
  await applebarWait(t, 6000);
  await shot('home-down');
  await t.tap(find.bySemanticsLabel('Toggle home panel').first);
  await shot('home-full');
  // Back lowers the sheet to the down stop.
  await t.binding.handlePopRoute();
  await applebarWait(t, 1500);
  for (final (name, index, label) in [
    ('payment', 1, 'Payment'),
    ('account', 3, 'Account'),
  ]) {
    if (find
        .byKey(const ValueKey('native-glass-tab-bar'))
        .evaluate()
        .isNotEmpty) {
      await applebarNativeTap(index);
    } else {
      await t.tap(find.text(label).last);
    }
    await shot(name);
  }
  await applebarNativeTap(0);
  await applebarWait(t, 1000);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('APPLEBAR simulator shots (base)', (t) async {
    await applebarShots(
      t,
      shot: (name) async {
        await applebarWait(t, 1500);
        // ignore: avoid_print
        print('APPLEBAR_SHOT $name');
        await applebarMark(name);
        await applebarWait(t, 1000);
      },
    );
    // ignore: avoid_print
    print('APPLEBAR_DONE');
  });
}
