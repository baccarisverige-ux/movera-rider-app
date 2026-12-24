import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/app_start.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner job "Fast start behind the intro" (REMINDERS 144/145): what starts
/// with the intro (position search, map load) starts before the boot steps
/// and the first screen, and never makes them wait.
void main() {
  test('early work starts first, the first screen comes after the boot '
      'steps, and nothing waits for the early work', () async {
    final log = <String>[];
    final bootGate = Completer<void>();
    final start = runAppStart(
      early: () {
        log.add('early');
        // Like a slow GPS: never finishes during the start.
        unawaited(Completer<void>().future);
      },
      boot: () async {
        log.add('boot');
        await bootGate.future;
        log.add('boot done');
      },
      firstScreen: () => log.add('first screen'),
    );
    await pumpEventQueue();
    expect(log, ['early', 'boot'], reason: 'early work after the boot steps');
    bootGate.complete();
    await start.timeout(const Duration(seconds: 1));
    expect(log, ['early', 'boot', 'boot done', 'first screen']);
  });

  test('L-RIDER-SAFARI-START: a boot step that throws still shows the first '
      'screen once, and the error is not hidden', () async {
    // CI run 51528153593 (main 53879d95, WebKit 390x844): an error thrown
    // during the start, and the page stayed empty (Flutter surface there,
    // nothing drawn), because the first screen came only after a boot that
    // ended well.
    final log = <String>[];
    final failure = StateError('a boot step failed');
    final start = runAppStart(
      early: () => log.add('early'),
      boot: () async {
        log.add('boot');
        throw failure;
      },
      firstScreen: () => log.add('first screen'),
    );
    await expectLater(
      start,
      throwsA(same(failure)),
      reason:
          'the error still reaches the crash reports and the page '
          'error check',
    );
    expect(log, ['early', 'boot', 'first screen']);
  });

  test('the page is told to load the map early only after a start that '
      'opened Home', () async {
    SharedPreferences.setMockInitialValues({});
    await rememberHomeFirst(true);
    expect((await SharedPreferences.getInstance()).getBool(homeFirstKey), true);
    await rememberHomeFirst(false);
    expect(
      (await SharedPreferences.getInstance()).containsKey(homeFirstKey),
      isFalse,
      reason: 'the sign-in screen keeps LT-4 (map loads on open)',
    );
  });
}
