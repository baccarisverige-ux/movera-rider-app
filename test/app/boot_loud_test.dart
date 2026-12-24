import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/app_start.dart';
import 'package:movera_rider/app/bootstrap.dart';

/// L-RIDER-SAFARI-START, the owner's conditions (08:49/08:52), L and the
/// release session (Q121, keep it loud):
/// 1. the first failed step's error reaches the crash reports AND goes on
///    as an uncaught error after the first screen (the steps that were
///    unguarded before; the older storage steps stay quiet);
/// 2. the crash handlers are set before any step;
/// 3. early() is inside the net: it throws, the first screen still comes.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The steps that were not guarded before this repair: loud.
  const loud = [
    'fonts',
    'session_expired_navigation',
    'maps_config',
    'glass_tab_bar',
    'orientations',
    'ride_pagehide',
    'safety_bridge',
    'map_owner_debug',
    'restart_watch',
    'lifecycle',
    'sos.not_sent_notice',
    'sos.retry',
    'language.follow_device',
    'rider_config',
    'legal.load',
  ];

  late FlutterExceptionHandler? flutterOnError;
  late ErrorCallback? platformOnError;
  setUp(() {
    flutterOnError = FlutterError.onError;
    platformOnError = PlatformDispatcher.instance.onError;
    debugBootStepsToRun = <String>{}; // no real step runs here
  });
  tearDown(() {
    debugBootStepGate = null;
    debugBootStepsToRun = null;
    FlutterError.onError = flutterOnError;
    PlatformDispatcher.instance.onError = platformOnError;
  });

  /// Runs the start as the app does; what reaches the zone uncaught.
  Future<({int firstScreen, List<Object> uncaught})> start({
    void Function()? early,
  }) async {
    var firstScreen = 0;
    final uncaught = <Object>[];
    final done = Completer<void>();
    runZonedGuarded(() {
      unawaited(
        runAppStart(
          early: early ?? () {},
          boot: runBootSteps,
          firstScreen: () => firstScreen++,
        ).whenComplete(done.complete),
      );
    }, (error, _) => uncaught.add(error));
    await done.future;
    await pumpEventQueue();
    return (firstScreen: firstScreen, uncaught: uncaught);
  }

  for (final step in loud) {
    test('1. $step throws: the first screen, then exactly that one error '
        'uncaught, and the later steps ran', () async {
      final failure = StateError('$step failed');
      final reached = <String>[];
      debugBootStepGate = (name) async {
        reached.add(name);
        if (name == step) throw failure;
      };
      final r = await start();
      expect(r.firstScreen, 1);
      expect(r.uncaught, [same(failure)]);
      expect(reached, contains('stored_session_owner'));
      expect(reached, contains('server_reads'));
    });
  }

  test('1. two steps throw: one uncaught error, the first', () async {
    final first = StateError('fonts failed');
    debugBootStepGate = (name) async {
      if (name == 'fonts') throw first;
      if (name == 'lifecycle') throw StateError('lifecycle failed');
    };
    final r = await start();
    expect(r.firstScreen, 1);
    expect(r.uncaught, [same(first)]);
  });

  test(
    '1. an old storage step throws: the first screen, it stays quiet',
    () async {
      debugBootStepGate = (name) async {
        if (name == 'stored_session_owner') throw StateError('storage');
      };
      final r = await start();
      expect(r.firstScreen, 1);
      expect(r.uncaught, isEmpty);
    },
  );

  test('1. on the web the error goes to the crash reports too, once; on a '
      'phone the zone hands it on (no double report)', () async {
    final failure = StateError('start failed');
    final web = <Object>[];
    await expectLater(
      startAndReport(
        () async => throw failure,
        record: (e, _) => web.add(e),
        web: true,
      ),
      throwsA(same(failure)),
    );
    expect(web, [same(failure)]);
    final phone = <Object>[];
    await expectLater(
      startAndReport(
        () async => throw failure,
        record: (e, _) => phone.add(e),
        web: false,
      ),
      throwsA(same(failure)),
    );
    expect(phone, isEmpty);
  });

  test('2. the crash handlers are set before the first step', () async {
    FlutterExceptionHandler? flutterAtFirst;
    ErrorCallback? platformAtFirst;
    var first = true;
    debugBootStepGate = (name) async {
      if (!first) return;
      first = false;
      flutterAtFirst = FlutterError.onError;
      platformAtFirst = PlatformDispatcher.instance.onError;
    };
    await start();
    expect(flutterAtFirst, isNot(same(flutterOnError)));
    expect(platformAtFirst, isNotNull);
    expect(platformAtFirst, isNot(same(platformOnError)));
  });

  test('3. early throws: the first screen still comes, the boot steps ran, '
      'and the error goes on', () async {
    final failure = StateError('early failed');
    final reached = <String>[];
    debugBootStepGate = (name) async => reached.add(name);
    final r = await start(early: () => throw failure);
    expect(r.firstScreen, 1);
    expect(reached, contains('stored_session_owner'));
    expect(r.uncaught, [same(failure)]);
  });
}
