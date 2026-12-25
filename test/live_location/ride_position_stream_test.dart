// The one native position stream of the phone while the driver comes (owner
// 2026-12-24): its settings, and that Home's stream never takes them away.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/ride_position_stream.dart';
import 'package:movera_rider/features/active_ride/application/ride_fix_watch.dart';

/// As the real plugin: one native stream for all listeners, made with the
/// first one's settings, gone with the last listener.
class _Native extends GeolocatorPlatform {
  final opened = <LocationSettings?>[];
  StreamController<Position>? _c;
  Stream<Position>? _stream;
  bool get running => _stream != null;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    if (_stream case final s?) return s;
    opened.add(locationSettings);
    final c = _c = StreamController<Position>();
    return _stream = c.stream.asBroadcastStream(
      onCancel: (sub) {
        unawaited(sub.cancel());
        if (identical(_c, c)) _stream = null;
      },
    );
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;

  void at(double lat, {DateTime? time}) => _c!.add(
    Position(
      latitude: lat,
      longitude: 18,
      timestamp: time ?? DateTime.now(),
      accuracy: 6,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ),
  );
  void fail() => _c!.addError(const LocationServiceDisabledException());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Native native;
  final watch = PhoneRideFixWatch();
  const repo = LocationRepository();

  setUp(() {
    GeolocatorPlatform.instance = native = _Native();
    debugDefaultTargetPlatformOverride = null;
  });
  tearDown(() {
    watch.stop();
    RidePositionStream.front = null;
  });

  test('Android: a location foreground service with its notice', () {
    final s = RidePositionStream.settingsFor(
      platform: TargetPlatform.android,
      noticeTitle: 'T',
      noticeText: 'B',
    );
    final notice = (s as AndroidSettings).foregroundNotificationConfig!;
    expect(notice.notificationTitle, 'T');
    expect(notice.notificationText, 'B');
    expect(notice.setOngoing, isTrue);
    expect(notice.enableWakeLock, isTrue);
    expect(notice.notificationIcon.name, 'ic_stat_share');
    expect(s.distanceFilter, 0);
  });

  test('iPhone: goes on in the background with the blue indicator', () {
    final s =
        RidePositionStream.settingsFor(
              platform: TargetPlatform.iOS,
              noticeTitle: 'T',
              noticeText: 'B',
            )
            as AppleSettings;
    expect(s.allowBackgroundLocationUpdates, isTrue);
    expect(s.showBackgroundLocationIndicator, isTrue);
    expect(s.pauseLocationUpdatesAutomatically, isFalse);
  });

  test('gives the newest place; stop ends the native stream', () async {
    watch.start();
    expect(await watch.latest(), isNull);
    native.at(59.1);
    native.at(59.2);
    await pumpEventQueue();
    expect((await watch.latest())!.point.latitude, 59.2);
    native.accuracy = LocationAccuracyStatus.reduced;
    expect(await watch.latest(), isNull, reason: 'Precise is off');
    watch.stop();
    await pumpEventQueue();
    expect(native.running, isFalse);
    expect(await watch.latest(), isNull);
  });

  test('iPhone: the place it kept from earlier is not "now"', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      watch.start();
      native.at(
        59.1,
        time: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      await pumpEventQueue();
      expect(await watch.latest(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Home\'s stream still runs: waits for it to go, then opens with '
      'its own settings', (t) async {
    final home = repo
        .getPositionStream(
          locationSettings: const LocationSettings(distanceFilter: 8),
        )
        .listen((_) {});
    watch.start();
    await t.pump();
    expect(native.opened, hasLength(1));
    unawaited(home.cancel());
    await t.pump(RidePositionStream.retryAfter);
    expect(native.opened, hasLength(2));
    expect(native.opened.last, isA<AndroidSettings>());
    watch.stop();
    await t.pump();
  });

  test('Home asks while it runs: hears the same places and is told when it '
      'ends, so the notice never stays', () async {
    watch.start();
    final heard = <double>[];
    var done = false;
    repo.getPositionStream().listen(
      (p) => heard.add(p.latitude),
      onDone: () => done = true,
    );
    native.at(59.3);
    await pumpEventQueue();
    expect(heard, [59.3]);
    expect(native.opened, hasLength(1));
    watch.stop();
    await pumpEventQueue();
    expect(done, isTrue);
    expect(native.running, isFalse);
  });

  test('iPhone: one error while locked does not end it', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    watch.start();
    native.fail();
    await pumpEventQueue();
    expect(native.running, isTrue);
    native.at(59.4);
    await pumpEventQueue();
    expect((await watch.latest())!.point.latitude, 59.4);
    expect(native.opened, hasLength(1));
  });

  test('location switched off and on: back in front it opens again', () async {
    watch.start();
    native.fail();
    await pumpEventQueue();
    expect(native.running, isFalse);
    watch.back();
    expect(native.opened, hasLength(2));
    native.at(59.4);
    await pumpEventQueue();
    expect((await watch.latest())!.point.latitude, 59.4);
    watch.back();
    expect(native.opened, hasLength(2), reason: 'not quiet: left alone');
  });
}
