import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/bootstrap.dart';

/// L-RIDER-SAFARI-START, L's review of 67cb804e: the first screen now comes
/// also when a boot step throws, so a step that throws early must not skip
/// the later ones. Home would open without the guard that wipes another
/// rider's stored data, the SOS-not-sent notice and retry, the emergency
/// numbers and the crash catcher. Every step is its own guarded boot step.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final early = [
    'fonts',
    'session_expired_navigation',
    'maps_config',
    'glass_tab_bar',
    'orientations',
    'ride_pagehide',
    'safety_bridge',
  ];
  const later = [
    'crash_catcher',
    'stored_session_owner',
    'emergency_numbers.restore',
    'sos.not_sent_notice',
    'sos.retry',
    'language.load',
    'server_reads',
  ];

  late FlutterExceptionHandler? flutterOnError;
  late ErrorCallback? platformOnError;
  setUp(() {
    flutterOnError = FlutterError.onError;
    platformOnError = PlatformDispatcher.instance.onError;
  });
  tearDown(() {
    debugBootStepGate = null;
    FlutterError.onError = flutterOnError;
    PlatformDispatcher.instance.onError = platformOnError;
  });

  test('every step throws: each one is still reached, in order, and the boot '
      'ends', () async {
    final reached = <String>[];
    debugBootStepGate = (name) async {
      reached.add(name);
      throw StateError('step $name failed');
    };
    // Owner 08:52 (keep it loud): the first failure of a step that was not
    // guarded before goes on once all steps have run.
    await expectLater(runBootSteps(), throwsA(isA<StateError>()));
    for (final name in [...early, ...later]) {
      expect(reached, contains(name), reason: '$name is not a guarded step');
    }
    expect(
      reached.indexOf('stored_session_owner'),
      lessThan(reached.indexOf('server_reads')),
    );
    expect(reached.toSet().length, reached.length, reason: 'a name twice');
  });
}
