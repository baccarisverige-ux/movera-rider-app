import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/app_start.dart';
import 'package:movera_rider/app/bootstrap.dart';

/// L-RIDER-SAFARI-START, the owner's order (ANSWERS-E 07:43/07:44): for each
/// step at the top of the boot, when THAT step throws, runApp still runs,
/// every later step still runs (another rider's session wipe, the SOS notice
/// and retry, the emergency numbers, the crash catcher), and the console
/// names the step, with no rider data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const top = [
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
    'server_reads',
  ];

  late FlutterExceptionHandler? flutterOnError;
  late ErrorCallback? platformOnError;
  late DebugPrintCallback print;
  setUp(() {
    flutterOnError = FlutterError.onError;
    platformOnError = PlatformDispatcher.instance.onError;
    print = debugPrint;
  });
  tearDown(() {
    debugBootStepGate = null;
    debugBootStepsToRun = null;
    debugPrint = print;
    FlutterError.onError = flutterOnError;
    PlatformDispatcher.instance.onError = platformOnError;
  });

  for (final step in top) {
    test('$step throws: runApp runs, every later step runs, the console '
        'names $step and nothing of the error', () async {
      final reached = <String>[];
      final console = <String>[];
      debugPrint = (message, {wrapWidth}) => console.add('$message');
      final failure = StateError('rider +46701234567 at Home');
      // The other steps are only counted here, not run (no real stores).
      debugBootStepsToRun = <String>{};
      debugBootStepGate = (name) async {
        reached.add(name);
        if (name == step) throw failure;
      };
      var firstScreen = 0;
      // Owner 08:52 (keep it loud): the error goes on after the first screen.
      await expectLater(
        runAppStart(
          early: () {},
          boot: runBootSteps,
          firstScreen: () => firstScreen++,
        ),
        throwsA(same(failure)),
      );
      expect(firstScreen, 1, reason: 'runApp after $step threw');
      for (final name in later) {
        expect(reached, contains(name), reason: '$name after $step threw');
      }
      // bootStep's own console line (also in a release build): the name
      // only. AppLog's error text goes to the console in debug builds only
      // (app_log.dart: `if (!kDebugMode) return;`), never in a release.
      final own = console.where((l) => l.startsWith('boot.step_failed'));
      expect(own, contains('boot.step_failed $step'));
      for (final line in own) {
        expect(line, matches(RegExp(r'^boot\.step_failed [a-z_.]+$')));
      }
    });
  }
}
