import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_cancelled_notice.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:movera_rider/features/safety/presentation/sos_not_sent_notice.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/safety_notice.dart';

import '../proof/waiting_play.dart';

/// The parts of `waiting` that alone are no news, each with the reason. A new
/// part of the contract goes here or in [ApiRideRealtime.waitingCompared].
const _leftOut = {
  'chargedSecondsNow': 'grows at every read; the app counts it itself',
  'chargedSoFar': 'grows at every read; the app counts it itself',
  'paidMinutes': 'grows at every read',
  'chargedSeconds': 'set at boarding, with a new version',
  'pausedSeconds': 'changes only together with away and freeUntil',
  'pauseCount': 'changes only together with away and freeUntil',
  'arrivedAt': 'set at arrival, with a new version',
  'arrivedBy': 'set at arrival, with a new version',
  'waitFrom': 'set at arrival, with a new version',
  'rules': 'set at arrival, with a new version',
  'freeWaitMin': 'set at arrival, with a new version',
  'perMin': 'set at arrival, with a new version',
  'noShowAfterMin': 'set at arrival, with a new version',
  'noShowFee': 'set at arrival, with a new version',
  'noShowDriverShare': 'set at arrival, with a new version',
};

/// Waiting news without a new trip version (the pause, its end, the two
/// messages), on the real screen with recorded server messages. The basic
/// cases are in test/proof/waiting_news_same_version_test.dart.
void main() {
  setUpWaitingPlay();
  setUp(SafetyNotice.reset);

  Finder message(String key) => find.byKey(ValueKey(key));
  final paid = message(paidShown);
  final noShow = message(noShowShown);

  Map<String, Object?> waitingAt(String plan, int second) => {
    ...((recordedWaits[plan] as Map)['reads'] as List).lastWhere(
          (r) => ((r as Map)['s'] as num) <= second,
        )['body']['waiting']
        as Map,
  };

  /// Half a second, frame by frame (one message slides out, one in).
  Future<void> soon(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  group('the compare list', () {
    test('every part of the wait the server sends is compared, or left out on '
        'purpose', () {
      // The recorded server messages. That the two lists name every part of
      // the contract is checked in tool/tests/test_waiting_news_contract.py.
      final parts = {
        for (final plan in ['normal', 'still', 'same_moment'])
          for (final read in (recordedWaits[plan] as Map)['reads'] as List)
            ...?((read as Map)['body']['waiting'] as Map?)?.keys,
      };
      expect(parts, containsAll(['away', 'freeUntil', 'alerts']));
      final compared = ApiRideRealtime.waitingCompared.toSet();
      final leftOut = _leftOut.keys.toSet();
      expect(compared.intersection(leftOut), isEmpty);
      expect(
        parts.difference(compared).difference(leftOut),
        isEmpty,
        reason: 'name the new part in waitingCompared or _leftOut',
      );
      expect(compared, {'away', 'freeUntil', 'noShowAt', 'alerts'});
    });

    testWidgets('a compared part alone is news; a growing number alone is '
        'not', (t) async {
      final p = WaitingPlay(t, 'still', stream: true, until: 100);
      await p.run();
      final base = waitingAt('still', 94);
      Future<int> news(Map<String, Object?> change) async {
        p.emit({'waiting': base});
        await p.wait(1);
        final before = p.heard.length;
        p.emit({
          'waiting': {...base, ...change},
        });
        await p.wait(1);
        return p.heard.length - before;
      }

      final results = {
        'away': await news({
          'away': {'since': base['arrivedAt']},
        }),
        'freeUntil': await news({'freeUntil': '2027-01-01T10:00:00.000Z'}),
        'noShowAt': await news({'noShowAt': '2027-01-01T10:00:00.000Z'}),
        'alerts': await news({
          'alerts': [
            {'kind': alertPaidWaitingStarted, 'at': base['arrivedAt']},
          ],
        }),
        'numbers': await news({
          'chargedSecondsNow': 77,
          'paidMinutes': 2,
          'chargedSoFar': {'amountMinor': 1234, 'currency': 'SEK'},
        }),
      };
      await p.close();
      expect(results, {
        'away': 1,
        'freeUntil': 1,
        'noShowAt': 1,
        'alerts': 1,
        'numbers': 0,
      });
    });
  });

  testWidgets('an older event changes nothing', (t) async {
    final p = WaitingPlay(t, 'normal', stream: true, until: 80);
    await p.run();
    final away = find.text(L10n.current.waitingPausedDriverAway);
    expect(away, findsOneWidget);
    final heard = p.heard.length;
    final before = {...waitingAt('normal', 64)};
    p.emit({'waiting': before}, sequence: 3);
    await p.wait(2);
    // A new sequence with an older trip version is old too.
    p.emit({'waiting': before}, version: 1);
    await p.wait(2);
    final still = away.evaluate().length;
    await p.close();
    expect((p.heard.length - heard, still), (0, 1));
  });

  group('the clock', () {
    for (final until in [404, 424]) {
      testWidgets('stands still while paused ($until s)', (t) async {
        final p = WaitingPlay(t, 'same_moment', stream: true, until: until);
        await p.run();
        final line = waitingClock().single;
        await p.close();
        // Paused 11 s before the end of the free wait; no paid clock.
        expect(line, matches(RegExp(r'^Free waiting 0:1[01]$')));
      });
    }

    for (final fast in [Duration.zero, Duration(seconds: 90)]) {
      testWidgets('after a pause: the free time left is the server\'s '
          '(phone ${fast.inSeconds} s fast)', (t) async {
        final p = WaitingPlay(
          t,
          'normal',
          stream: true,
          until: 350,
          phoneFast: fast,
        );
        await p.run();
        final line = waitingClock().single;
        final passed = p.realSeconds;
        await p.close();
        // Server: free until 400 s.
        final left = int.parse(
          RegExp(r'^Free waiting 0:(\d\d)$').firstMatch(line)![1]!,
        );
        expect(left + passed, inInclusiveRange(49, 51));
      });
    }

    testWidgets('after a pause in the paid time: the paid time is the '
        'server\'s', (t) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 624);
      await p.run();
      final line = waitingClock().single;
      final passed = p.realSeconds;
      await p.close();
      final server = waitingAt('normal', 624)['chargedSecondsNow']! as int;
      final m = RegExp(r'^Waiting \+(\d+):(\d\d) ').firstMatch(line)!;
      final shown = int.parse(m[1]!) * 60 + int.parse(m[2]!);
      expect(shown - passed, inInclusiveRange(server - 1, server + 1));
    });
  });

  group('two messages in a row', () {
    testWidgets('free waiting is over first, then the no-show one; each once, '
        'without sound or vibration', (t) async {
      final noise = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method.startsWith('HapticFeedback') ||
              call.method.startsWith('SystemSound')) {
            noise.add(call.method);
          }
          return null;
        },
      );
      final p = WaitingPlay(t, 'normal', stream: true, until: 399);
      await p.run();
      noise.clear();
      final seen = <String>[];
      void look() {
        for (final (name, finder) in [('paid', paid), ('noShow', noShow)]) {
          final up = finder.evaluate().isNotEmpty;
          if (up && (seen.isEmpty || seen.last != name)) seen.add(name);
        }
        expect(paid.evaluate().length + noShow.evaluate().length, lessThan(2));
      }

      while (p.second < 420) {
        await p.step();
        look();
      }
      // The same alerts again, with other news and a new subscription's read.
      p.emit({
        'waiting': {
          ...waitingAt('normal', 414),
          'noShowAt': '2020-01-01T10:00:00.000Z',
        },
      });
      for (var i = 0; i < 8; i++) {
        await p.wait(1);
        look();
      }
      await p.close();
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      expect(seen, ['paid', 'noShow']);
      expect(noise, isEmpty);
    });

    for (final (name, change) in [
      ('the ride started', {'status': 'in_trip'}),
      ('the ride was cancelled', {'status': 'cancelled_by_rider'}),
      ('the ride ended as a no-show', {'status': 'no_show'}),
    ]) {
      testWidgets('$name: the message goes away and the next one never '
          'comes', (t) async {
        final p = WaitingPlay(t, 'normal', stream: true, until: 401);
        AppScope.instance.ride.restoreFromBackend(RideStatus.driverWaiting);
        await p.run();
        expect(paid, findsOneWidget);
        p.emit(change, version: 99);
        await p.wait(2);
        final gone = paid.evaluate().isEmpty;
        var late = false;
        for (var i = 0; i < 10; i++) {
          await p.wait(1);
          late |= noShow.evaluate().isNotEmpty;
        }
        await p.close();
        expect((gone, late), (true, false));
      });
    }

    testWidgets('"Your driver is here" still open: the messages wait until '
        'the rider closes it', (t) async {
      final p = WaitingPlay(
        t,
        'normal',
        stream: true,
        until: 420,
        closeArrived: false,
      );
      await p.run();
      expect(find.byType(DriverArrivedSheet), findsOneWidget);
      final under = (p.shown[paidShown], p.shown[noShowShown]);
      await p.closeArrivedSheet();
      await p.wait(2);
      final first = (paid.evaluate().length, noShow.evaluate().length);
      await p.wait(5);
      final then = (paid.evaluate().length, noShow.evaluate().length);
      await p.close();
      expect(under, (null, null));
      expect([first, then], [(1, 0), (0, 1)]);
    });

    testWidgets('the driver leaves before the second message: it is not '
        'shown while away', (t) async {
      final p = WaitingPlay(t, 'same_moment', stream: true, until: 425);
      await p.run();
      await p.close();
      // Both came in the second the driver was found away.
      expect(p.shown[noShowShown], isNull);
    });

    testWidgets('back with free time left again: the message comes at the '
        'moved end, not before', (t) async {
      // The phone's clock is the real one here, and the play itself takes
      // real time: seconds more on a busy machine (L-UNSTABLE-TESTS, E9; it
      // was red under load because the moved end had already passed). So
      // the moved end is set from the real time the play really took, 5 s
      // ahead, and the test sleeps until that end has passed.
      final real = Stopwatch()..start();
      final p = WaitingPlay(t, 'same_moment', stream: true, until: 429);
      await p.run();
      final endAfter = real.elapsed + const Duration(seconds: 5);
      final end = DateTime.parse(
        (recordedWaits['same_moment'] as Map)['t0'] as String,
      ).add(const Duration(seconds: 429)).add(endAfter).toIso8601String();
      final back = {
        ...waitingAt('same_moment', 424),
        'freeUntil': end,
        'noShowAt': end,
      }..remove('away');
      p.emit({'waiting': back});
      await p.wait(1);
      final before = paid.evaluate().length;
      final line = waitingClock().single;
      final lookedAt = real.elapsed;
      final left = endAfter - real.elapsed + const Duration(milliseconds: 300);
      if (left > Duration.zero) sleep(left);
      // The screen's own timer counts the same 5 s on the test's clock.
      await p.wait(5);
      final after = paid.evaluate().length;
      await p.close();
      expect(
        lookedAt < endAfter,
        isTrue,
        reason: 'the first look must come before the moved end',
      );
      expect(line, startsWith('Free waiting 0:0'));
      expect((before, after), (0, 1));
    });
  });

  group('safety first', () {
    testWidgets('a waiting message on the screen makes room for "driver '
        'cancelled" at once', (t) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 401);
      await p.run();
      expect(paid, findsOneWidget);
      showDriverCancelledNotice(
        t.element(find.byType(WaitingForDriver)),
        driverName: 'Driver A',
      );
      await soon(t);
      final up = find.byType(DriverCancelledNotice).evaluate().length;
      // The no-show message is still true here: it waits its turn.
      var over = false;
      for (var i = 0; i < 4; i++) {
        await p.wait(1);
        over |=
            noShow.evaluate().isNotEmpty &&
            find.byType(DriverCancelledNotice).evaluate().isNotEmpty;
      }
      await p.wait(5);
      final after = noShow.evaluate().length;
      await p.close();
      expect((up, over, after), (1, false, 1));
    });

    testWidgets('a waiting message behind another one does not delay '
        '"driver cancelled"', (t) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 399);
      await p.run();
      final context = t.element(find.byType(WaitingForDriver));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('another message'),
          duration: Duration(seconds: 6),
        ),
      );
      await p.step();
      await p.step();
      // It does not push the other message away any more.
      expect(find.text('another message'), findsOneWidget);
      expect(paid, findsNothing);
      showDriverCancelledNotice(context, driverName: 'Driver A');
      await soon(t);
      final up = find.byType(DriverCancelledNotice).evaluate().length;
      await p.wait(12);
      await p.close();
      expect(up, 1);
    });

    testWidgets('a waiting message does not come over "driver cancelled"', (
      t,
    ) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 398);
      await p.run();
      showDriverCancelledNotice(
        t.element(find.byType(WaitingForDriver)),
        driverName: 'Driver A',
      );
      while (p.second < 402) {
        await p.step();
      }
      final up = find.byType(DriverCancelledNotice).evaluate().length;
      final waiting = paid.evaluate().length;
      await p.close();
      expect((up, waiting), (1, 0));
    });

    testWidgets('while the Ride Check card is open no waiting message comes; '
        'it comes when the card is closed', (t) async {
      addTearDown(() => RideCheckController.sharedForTest = null);
      final p = WaitingPlay(t, 'normal', stream: true, until: 398);
      await p.run();
      final opened = await RideCheckController.shared.open(
        RideCheckTrigger.longStop,
        rideId: 'trip-1',
        again: true,
      );
      expect(opened, RideCheckOpenResult.shown);
      while (p.second < 412) {
        await p.step();
      }
      final during = paid.evaluate().length + noShow.evaluate().length;
      RideCheckController.shared.imOk();
      await p.wait(3);
      final open = RideCheckController.shared.blocks('trip-1');
      final after = paid.evaluate().length;
      await p.close();
      expect((during, open, after), (0, false, 1));
    });

    testWidgets('"SOS not sent" opens over a waiting message and can be '
        'closed', (t) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 401);
      await p.run();
      expect(paid, findsOneWidget);
      final notice = SosNotSentNotice.instance;
      addTearDown(notice.resetForTesting);
      final where = t.element(find.byType(WaitingForDriver));
      notice.context = () => where;
      notice.raise();
      await p.wait(1);
      final dialog = find.byKey(const ValueKey('sos-not-sent-notice'));
      expect(dialog, findsOneWidget);
      await t.tap(find.text(L10n.current.close));
      await p.wait(1);
      final left = dialog.evaluate().length;
      await p.close();
      expect(left, 0);
    });
  });

  group('after the background', () {
    void life(WidgetTester t, AppLifecycleState state) =>
        t.binding.handleAppLifecycleStateChanged(state);
    void away(WidgetTester t) {
      life(t, AppLifecycleState.inactive);
      life(t, AppLifecycleState.hidden);
      life(t, AppLifecycleState.paused);
    }

    void back(WidgetTester t) {
      life(t, AppLifecycleState.hidden);
      life(t, AppLifecycleState.inactive);
      life(t, AppLifecycleState.resumed);
    }

    testWidgets('a message that is still true is shown on return, once', (
      t,
    ) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 399);
      await p.run();
      away(t);
      while (p.second < 430) {
        await p.step();
      }
      back(t);
      await p.wait(1);
      final first = (paid.evaluate().length, noShow.evaluate().length);
      await p.wait(6);
      final then = (paid.evaluate().length, noShow.evaluate().length);
      await p.wait(8);
      final last = (paid.evaluate().length, noShow.evaluate().length);
      await p.close();
      expect([first, then, last], [(1, 0), (0, 1), (0, 0)]);
    });

    testWidgets('the ride started meanwhile: no old message is played back', (
      t,
    ) async {
      final p = WaitingPlay(t, 'normal', stream: true, until: 399);
      await p.run();
      away(t);
      while (p.second < 405) {
        await p.step();
      }
      p.emit({'status': 'in_trip'}, version: 99);
      await p.wait(1);
      back(t);
      var old = false;
      for (var i = 0; i < 12; i++) {
        await p.wait(1);
        old |= paid.evaluate().isNotEmpty || noShow.evaluate().isNotEmpty;
      }
      await p.close();
      expect(old, isFalse);
    });
  });

  testWidgets('no new server reads: one read for the whole wait', (t) async {
    final p = WaitingPlay(t, 'normal', stream: true, until: 600);
    await p.run();
    await p.close();
    expect(p.reads, 1);
  });

  // The contract's texts (autoArrive.stops.texts.riderStopPaused), checked
  // against its copy in tool/tests/test_waiting_news_contract.py.
  for (final MapEntry(key: lang, value: text) in const {
    'sv': 'Väntetiden är pausad: din förare är inte vid stoppet.',
    'fr': 'Temps d’attente en pause : votre chauffeur n’est plus à l’arrêt.',
    'en': 'Waiting time paused: your driver is away from the stop.',
  }.entries) {
    test('the middle stop has its own pause text ($lang)', () {
      final l10n = lookupAppLocalizations(Locale(lang));
      expect(l10n.stopWaitingPausedDriverAway, text);
      expect(
        l10n.stopWaitingPausedDriverAway,
        isNot(l10n.waitingPausedDriverAway),
      );
    });
  }
}
