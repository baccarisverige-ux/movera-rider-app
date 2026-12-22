import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../fixtures/open_cancel_via_menu.dart';
import 'waiting_play.dart';

/// The proof, made before the repair. The server tells "waiting paused", "pause over",
/// "paid waiting has started" and "no-show possible" with the SAME trip
/// version. Does the rider's real waiting screen show them?
///
/// data/waiting_news_server.json is recorded from movera-server b2b9b248
/// (its own test world: the real location route, the real timers, the rider's
/// own view of every event and read), one position every 10 s, seconds
/// counted from Arrived. Names and ids are replaced.
/// - normal: away 60-160 s and 500-560 s, on board at 640 s.
/// - still: the phone sends the same position again (a parked car).
/// - stop: at a middle stop from 20 s, away 60-160 s (positions with the ETA
///   tick every 30 s, as on the road).
/// - same_moment: the driver is found away in the very second the free wait
///   ends (rare), back at 430 s.
void main() {
  setUpWaitingPlay();

  Future<WaitingPlay> play(
    WidgetTester tester,
    String plan, {
    required bool stream,
    required int until,
    bool bare = false,
  }) async {
    final p = WaitingPlay(
      tester,
      plan,
      stream: stream,
      until: until,
      bare: bare,
    );
    await p.run();
    // ignore: avoid_print
    print(
      'SEEN $plan stream=${stream ? 'good' : 'down'}: '
      'paused=${p.paused} paid=${p.shown[paidShown]} '
      'noShow=${p.shown[noShowShown]} reads=${p.reads} | HEARD '
      'paused=${p.heardPaused} '
      'paid=${p.heardAlert(alertPaidWaitingStarted)} '
      'noShow=${p.heardAlert(alertNoShowPossible)}',
    );
    return p;
  }

  for (final stream in [true, false]) {
    final how = stream ? 'stream good' : 'stream down (reads every 10 s)';
    final late = stream ? 1 : 10;

    testWidgets('normal, $how: paused and pause over are shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 600);
      await p.close();
      expect(p.paused.map((e) => e.$2), [true, false, true, false]);
      for (final (i, server) in [70, 170, 510, 570].indexed) {
        expect(p.paused[i].$1, inInclusiveRange(server, server + late));
      }
    });

    testWidgets('normal, $how: "free waiting is over" is shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 440);
      await p.close();
      // In one read with the no-show message only the last one stays up.
      final at = stream
          ? p.shown[paidShown]
          : p.heardAlert(alertPaidWaitingStarted);
      expect(at, isNotNull);
      expect(at, inInclusiveRange(400, 400 + late));
    });

    testWidgets('normal, $how: "may now end the ride as a no-show" is '
        'shown', (t) async {
      final p = await play(t, 'normal', stream: stream, until: 490);
      await p.close();
      expect(p.shown[noShowShown], isNotNull, reason: '90 s after the server');
      expect(p.shown[noShowShown], inInclusiveRange(400, 400 + late + 5));
    });

    testWidgets('still phone, $how: "free waiting is over" is shown', (
      t,
    ) async {
      final p = await play(t, 'still', stream: stream, until: 390);
      await p.close();
      final at = stream
          ? p.shown[paidShown]
          : p.heardAlert(alertPaidWaitingStarted);
      expect(at, isNotNull, reason: '90 s after the server');
    });

    testWidgets('still phone, $how: the no-show message is shown', (t) async {
      final p = await play(t, 'still', stream: stream, until: 390);
      await p.close();
      expect(p.shown[noShowShown], isNotNull, reason: '90 s after the server');
    });

    testWidgets('middle stop, $how: paused and pause over are shown', (
      t,
    ) async {
      final p = await play(t, 'stop', stream: stream, until: 230);
      await p.close();
      expect(p.paused.map((e) => e.$2), [true, false]);
      for (final (i, server) in [70, 170].indexed) {
        expect(p.paused[i].$1, inInclusiveRange(server, server + late));
      }
    });

    testWidgets('rare, $how: away in the second the free wait ends is '
        'shown', (t) async {
      final p = await play(t, 'same_moment', stream: stream, until: 425);
      await p.close();
      expect(p.shown[awayShown], isNotNull, reason: '125 s after the server');
      expect(p.shown[awayShown], inInclusiveRange(300, 300 + late));
    });
  }

  testWidgets('middle stop, constructed: no position and no ETA between the '
      'events: paused and pause over are shown', (t) async {
    final p = await play(t, 'stop', stream: true, until: 230, bare: true);
    await p.close();
    expect(p.paused.map((e) => e.$2), [true, false]);
    expect(p.heardPaused, [(70, true), (170, false)]);
  });

  testWidgets('normal, stream good: after the first pause the clock counts '
      'to the moved end of the free wait', (t) async {
    final p = await play(t, 'normal', stream: true, until: 350);
    // Server: free until 400 s, so 50 s of free waiting are left.
    // ignore: avoid_print
    print('SEEN normal at 350 s: ${waitingClock()}');
    final line = waitingClock().single;
    await p.close();
    expect(line, startsWith('Free waiting 0:'));
  });

  testWidgets('rare, stream good: the clock stands still and the cancel '
      'sheet says no fee while the driver is away', (t) async {
    final p = await play(t, 'same_moment', stream: true, until: 404);
    final clock = waitingClock();
    await openCancelViaMenu(t);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final fee = [
      for (final e in find.byType(Text).evaluate())
        if ((e.widget as Text).data case final String s
            when s.startsWith('Cancelling now') ||
                s == L10n.current.noFeeToCancel)
          s,
    ];
    // ignore: avoid_print
    print('SEEN rare at 404 s: clock=$clock cancel=$fee');
    await p.close();
    expect(fee, [L10n.current.noFeeToCancel]);
  });
}
