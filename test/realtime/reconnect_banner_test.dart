// The rider's banner "Ansluter igen" (RealtimeState.reconnecting): never on a
// healthy line, and gone as soon as a read is answered again.
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/realtime_connection_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'banner_server.dart';

RideSnapshot _snapshot() => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'A',
  destinationAddress: 'B',
  pickupLat: 59.33,
  pickupLng: 18.06,
  destinationLat: 59.34,
  destinationLng: 18.07,
  rideType: 'Movera',
  price: 100,
  paymentMethod: 'cash',
  rideId: 'trp_1',
);

RideRestoreCoordinator _coordinator(
  ProofServer s, {
  Duration readerTakes = Duration.zero,
}) => RideRestoreCoordinator(
  reader: () async {
    if (readerTakes > Duration.zero) await Future<void>.delayed(readerTakes);
    return _snapshot();
  },
  skipRestore: () => false,
  resync: s.rt.reconnectAndResync,
  authRequired: () => false,
  authPreview: () => false,
  sessionUnreadable: () => false,
  pendingCancel: (_) async => null,
  serverActiveTrip: () async => null,
)..showing = RestoredSurface.finding;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void show(String what, ProofServer s) => debugPrint(
    'MEASURED $what: banner spans '
    '${s.reconnecting.map((e) => '${secs(e.from)}..${e.to == null ? 'still up' : secs(e.to!)}').toList()}'
    ' total ${secs(s.shownFor)}; state now ${s.connection.state.name}; '
    'reads at ${s.reads.map(secs).toList()}, streams at ${s.streams.map(secs).toList()}',
  );

  test('CONTROL a healthy booking never says "Ansluter igen"', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      async.elapse(const Duration(minutes: 5));
      show('healthy open', s);
      expect(s.reconnecting, isEmpty);
      expect(s.connection.state, RealtimeState.connected);
      s.close();
    });
  });

  group('never shows when nothing is wrong (stream up, server answers)', () {
    for (final answer in [300, 1000, 3000]) {
      test('app to the front (real resumeIfNeeded), read takes $answer ms', () {
        fakeAsync((async) {
          final s = ProofServer(async)..openHealthy();
          s.usual = Read(ms(answer));
          _coordinator(s).resumeIfNeeded();
          async.elapse(const Duration(seconds: 30));
          show('app to front, read $answer ms', s);
          expect(s.rt.isStreamUp('trp_1'), isTrue);
          expect(
            s.shownFor,
            Duration.zero,
            reason: 'nothing is wrong: no "Ansluter igen"',
          );
          s.close();
        });
      });
    }

    test(
      'forced re-read while a read is already running (1 s left of 3 s)',
      () {
        fakeAsync((async) {
          final s = ProofServer(async);
          s.usual = Read(ms(3000));
          s.open();
          async.elapse(ms(2000));
          s.rt.reconnectAndResync('trp_1');
          async.elapse(const Duration(seconds: 30));
          show(
            'forced while first read runs (forced at 2.0 s, answer 3.0 s)',
            s,
          );
          expect(s.reads, hasLength(1), reason: 'control: no second read');
          expect(s.shownFor, Duration.zero);
          s.close();
        });
      },
    );

    test('app to the front with an expired sign-in (401, refresh, again)', () {
      fakeAsync((async) {
        final tokens = MemoryTokenStore()..save(access: 'a1', refresh: 'r1');
        final s = ProofServer(async, tokens: tokens, goodToken: 'a1')
          ..openHealthy();
        s.goodToken = 'a2';
        _coordinator(s).resumeIfNeeded();
        async.elapse(const Duration(seconds: 30));
        show('app to front, 401 + refresh + read, 300 ms each', s);
        expect(s.refreshes, hasLength(1));
        expect(s.shownFor, Duration.zero);
        s.close();
      });
    });

    testWidgets('the real banner shows "Ansluter igen" on a healthy resume', (
      tester,
    ) async {
      final c = RealtimeConnection();
      L10n.use('sv');
      addTearDown(() => L10n.use('en'));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('sv'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: RealtimeConnectionBanner(connection: c)),
        ),
      );
      // The states are those the real transport gave in a healthy resume.
      final states = <RealtimeState>[];
      fakeAsync((async) {
        final s = ProofServer(async)..openHealthy();
        s.connection.states.listen(states.add);
        s.rt.reconnectAndResync('trp_1');
        async.elapse(const Duration(seconds: 5));
        s.close();
      });
      debugPrint('MEASURED states on a healthy resume: $states');
      var seen = false;
      for (final state in states) {
        c.state = state;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        seen = seen || find.text('Ansluter igen').evaluate().isNotEmpty;
      }
      c.dispose();
      expect(seen, isFalse, reason: 'the words of the owner\'s picture');
    });
  });

  group('goes by itself (one failed read, stream up all the time)', () {
    void failedRead(String what, {required bool first, Duration? eventAfter}) {
      test(
        '$what, next trip event ${eventAfter == null ? 'never' : 'after ${eventAfter.inSeconds} s'}',
        () {
          fakeAsync((async) {
            final s = ProofServer(async);
            if (first) {
              // The stream opens at 0.2 s and replays; the read drops at 1 s.
              s.script.add(Read(ms(1000), drop: true));
              s.open();
              async.elapse(ms(1000));
            } else {
              s.openHealthy();
              s.script.add(Read(ms(300), drop: true));
              _coordinator(s).resumeIfNeeded();
              async.elapse(ms(300));
            }
            expect(s.rt.isStreamUp('trp_1'), isTrue, reason: 'control');
            expect(s.connection.state, RealtimeState.reconnecting);
            final readsThen = s.reads.length;
            if (eventAfter != null) {
              async.elapse(eventAfter);
              s.send(
                tripEvent(3, {
                  ...s.trip,
                  'status': 'offered',
                  'version': 3,
                }, proofT0.add(async.elapsed)),
              );
              async.elapse(const Duration(seconds: 5));
            } else {
              async.elapse(const Duration(minutes: 10));
            }
            show('$what, event ${eventAfter ?? 'never'}', s);
            debugPrint(
              '  new reads after the failure: ${s.reads.length - readsThen}',
            );
            expect(
              s.shownFor,
              lessThanOrEqualTo(const Duration(seconds: 15)),
              reason: 'back to connected by itself within 15 s',
            );
            expect(
              s.reads.length,
              greaterThan(readsThen),
              reason: 'the failed read is tried again',
            );
            s.close();
          });
        },
      );
    }

    for (final e in [
      const Duration(seconds: 10),
      const Duration(seconds: 30),
      null,
    ]) {
      failedRead('first read after booking drops', first: true, eventAfter: e);
      failedRead('re-read on app to front drops', first: false, eventAfter: e);
    }

    test('first read drops BEFORE the stream opens and replays', () {
      fakeAsync((async) {
        final s = ProofServer(async, streamAfter: ms(500));
        s.script.add(Read(ms(100), drop: true));
        s.open();
        async.elapse(const Duration(minutes: 2));
        show('first read drops at 0.1 s, stream replays at 0.5 s', s);
        expect(s.shownFor, lessThanOrEqualTo(const Duration(seconds: 15)));
        s.close();
      });
    });

    test('app to the front, the first try gets no answer (dead socket)', () {
      fakeAsync((async) {
        final s = ProofServer(async)..openHealthy();
        s.script.add(const Read(Duration.zero, never: true));
        _coordinator(s).resumeIfNeeded();
        async.elapse(const Duration(minutes: 2));
        show('app to front, first try unanswered (30 s limit, then 0.3 s)', s);
        expect(s.shownFor, lessThanOrEqualTo(const Duration(seconds: 15)));
        s.close();
      });
    });
  });

  test('the line was away, its reads failed: back without any trip event', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      // A tunnel: the stream ends and the reads drop; then the stream is
      // back and brings nothing new.
      s.usual = Read(ms(100), drop: true);
      s.line!.close();
      s.streamDown = true;
      async.elapse(const Duration(seconds: 12));
      expect(s.connection.state, isNot(RealtimeState.connected));
      s
        ..streamDown = false
        ..usual = Read(ms(300));
      Duration? up;
      while (up == null) {
        async.elapse(ms(100));
        if (s.rt.isStreamUp('trp_1')) up = async.elapsed;
      }
      async.elapse(const Duration(seconds: 10));
      show('line back at ${secs(up)}', s);
      expect(s.connection.state, RealtimeState.connected);
      s.close();
    });
  });

  test('an answered read ends the reading again: the stream alone follows', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      s.script.addAll([for (var i = 0; i < 4; i++) Read(ms(300), drop: true)]);
      s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(minutes: 1));
      // 4 dropped, 1 answered: never sooner than the contract's 5 s
      // (`pickupWaiting.follow.minPollSeconds`), then the 8 s pace.
      expect(s.reads.skip(1).map((d) => d.inMilliseconds), [
        3000,
        8300,
        13600,
        18900,
        27200,
      ]);
      expect(s.connection.state, RealtimeState.connected);
      async.elapse(const Duration(minutes: 10));
      expect(s.reads, hasLength(6));
      s.close();
    });
  });

  test('away from the app a failed read waits the slow pace', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      addTearDown(() => ApiRideRealtime.setAppInBackground(false));
      ApiRideRealtime.setAppInBackground(true);
      s.script.add(Read(ms(300), drop: true));
      s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(seconds: 50));
      expect(s.reads, hasLength(2));
      ApiRideRealtime.setAppInBackground(false);
      async.elapse(const Duration(seconds: 1));
      expect(s.reads, hasLength(3));
      expect(s.connection.state, RealtimeState.connected);
      s.close();
    });
  });

  test('nothing is read after the ride is left', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      s.script.add(Read(ms(300), drop: true));
      s.rt.reconnectAndResync('trp_1');
      async.elapse(ms(500));
      s.sub!.cancel();
      async.elapse(const Duration(minutes: 1));
      expect(s.reads, hasLength(2));
      s.close();
    });
  });

  test('a ride the server does not know is not given up sooner than before: '
      'the reads beside the stream do not count', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      s.usual = Read(ms(300), status: 404);
      s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(minutes: 5));
      expect(s.rt.isStreamUp('trp_1'), isTrue);
      final before = s.events.length;
      s.send(
        tripEvent(3, {
          ...s.trip,
          'status': 'offered',
          'version': 3,
        }, proofT0.add(async.elapsed)),
      );
      async.elapse(const Duration(seconds: 1));
      expect(s.events.length, greaterThan(before));
      expect(s.connection.state, RealtimeState.connected);
      s.close();
    });
  });

  test('three asked reads in a row that say the ride is unknown still pause '
      'the ride, as before', () {
    fakeAsync((async) {
      final s = ProofServer(async)..openHealthy();
      s.usual = Read(ms(300), status: 404);
      for (var i = 0; i < 3; i++) {
        expect(s.rt.isStreamUp('trp_1'), isTrue);
        s.rt.reconnectAndResync('trp_1');
        async.elapse(const Duration(seconds: 1));
      }
      expect(s.rt.isStreamUp('trp_1'), isFalse);
      expect(s.connection.state, RealtimeState.failed);
      s.close();
    });
  });

  // The rider's own cancel that did not reach the server. It can cost a fee:
  // each case holds on the code before this change too, to the same second.
  group('the kept cancel of the rider', () {
    const path = '/api/v1/trips/trp_1/cancel';
    void kept(
      String what,
      void Function(FakeAsync async, ProofServer s) run, {
      PendingCancel cancel = const PendingCancel(
        rideId: 'trp_1',
        idempotencyKey: 'k-1',
      ),
    }) => test(what, () {
      fakeAsync((async) {
        PendingCancelStore.remove('trp_1');
        final s = ProofServer(async)..openHealthy();
        FindingDriverController.watchReconnectForPendingCancels(
          s.connection,
          api: s.api,
        );
        PendingCancelStore.add(cancel);
        async.flushMicrotasks();
        run(async, s);
        debugPrint(
          'MEASURED $what: sent at ${s.posts.map((p) => secs(p.at)).toList()}',
        );
        FindingDriverController.debugStopReconnectFlush();
        PendingCancelStore.remove('trp_1');
        async.flushMicrotasks();
        s.close();
      });
    });

    kept('healthy line, app to the front: sent once', (async, s) {
      s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(minutes: 2));
      // Asked at 3.0 s, answered at 3.3 s, the fee read again: 3.6 s.
      expect(s.posts, [(at: ms(3600), path: path)]);
    });

    void away(FakeAsync async, ProofServer s, {required bool front}) {
      s.usual = Read(ms(100), drop: true);
      s.line!.close();
      s.streamDown = true;
      async.elapse(const Duration(seconds: 12));
      s
        ..streamDown = false
        ..usual = Read(ms(300));
      if (front) s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(minutes: 2));
    }

    kept('the line was lost, app to the front: sent once', (async, s) {
      away(async, s, front: true);
      // Front at 15.0 s, answered at 15.3 s, the fee read again: 15.6 s.
      expect(s.posts, [(at: ms(15600), path: path)]);
    });

    kept('the line was lost and its next reads answer: sent once', (async, s) {
      s.usual = Read(ms(100), drop: true);
      s.line!.close();
      s.streamDown = true;
      async.elapse(const Duration(seconds: 12));
      // The stream stays away, the poll is answered again at 23.3 s.
      s.usual = Read(ms(300));
      async.elapse(const Duration(minutes: 2));
      expect(s.posts, [(at: ms(23600), path: path)]);
    });

    kept('the server answers the cancel late: still sent once', (async, s) {
      s.postAfter = const Duration(seconds: 8);
      for (var i = 0; i < 3; i++) {
        s.rt.reconnectAndResync('trp_1');
        async.elapse(const Duration(seconds: 2));
      }
      async.elapse(const Duration(minutes: 1));
      expect(s.posts, [(at: ms(3600), path: path)]);
    });

    Map<String, Object?> money(int minor) => {
      'amountMinor': minor,
      'currency': 'SEK',
    };
    void costs(ProofServer s, int minor) => s.trip = {
      ...s.trip,
      'status': 'driver_to_pickup',
      'version': 5,
      'sequence': 5,
      'cancelPreview': {'feeNow': money(minor), 'kind': 'cancel'},
    };
    const shown = PendingCancel(
      rideId: 'trp_1',
      idempotencyKey: 'k-1',
      feeShown: Money(5000),
    );

    for (final lost in [false, true]) {
      final line = lost ? 'the line was lost' : 'healthy line';
      void back(FakeAsync async, ProofServer s) {
        if (lost) return away(async, s, front: true);
        s.rt.reconnectAndResync('trp_1');
        async.elapse(const Duration(minutes: 2));
      }

      kept('$line, the fee is now higher than shown: never sent', (async, s) {
        costs(s, 5001);
        back(async, s);
        expect(s.posts, isEmpty);
      }, cancel: shown);

      kept('$line, the fee is as shown: sent once', (async, s) {
        costs(s, 5000);
        back(async, s);
        expect(s.posts, hasLength(1));
      }, cancel: shown);

      kept(
        '$line, a driver took the ride since the tap: never sent',
        (async, s) {
          costs(s, 0);
          back(async, s);
          expect(s.posts, isEmpty);
        },
        cancel: const PendingCancel(
          rideId: 'trp_1',
          idempotencyKey: 'k-1',
          whileSearching: true,
        ),
      );
    }
  });

  test('a read that fails first and is then answered: the kept cancel is '
      'sent once', () {
    fakeAsync((async) {
      PendingCancelStore.remove('trp_1');
      final s = ProofServer(async)..openHealthy();
      FindingDriverController.watchReconnectForPendingCancels(
        s.connection,
        api: s.api,
      );
      PendingCancelStore.add(
        const PendingCancel(rideId: 'trp_1', idempotencyKey: 'k-1'),
      );
      async.flushMicrotasks();
      s.script.add(Read(ms(300), drop: true));
      s.rt.reconnectAndResync('trp_1');
      async.elapse(const Duration(minutes: 2));
      expect(s.posts.map((p) => p.at), [ms(8900)]);
      FindingDriverController.debugStopReconnectFlush();
      PendingCancelStore.remove('trp_1');
      async.flushMicrotasks();
      s.close();
    });
  });
}
