import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/application/live_eta_poller.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';

/// v0.18.204 (contract.json#livePickupEta; Fable live ETA step 4): the
/// Choose-your-ride poller, the live state and the no-flip-flop minutes.
class _Source implements PickupEtaSource {
  final List<GeoPoint> asked = [];
  final List<Completer<PickupEtaAnswer>> pending = [];
  Object? Function()? fail;
  PickupEtaAnswer Function()? answer;

  @override
  Future<PickupEtaAnswer> at(GeoPoint pickup) {
    asked.add(pickup);
    final error = fail?.call();
    if (error != null) return Future<PickupEtaAnswer>.error(error);
    final ready = answer;
    if (ready != null) return Future.value(ready());
    final c = Completer<PickupEtaAnswer>();
    pending.add(c);
    return c.future;
  }
}

final _t0 = DateTime.utc(2026, 12, 5, 10);
PickupEtaAnswer _answer({
  int poll = 12,
  int stale = 30,
  Map<String, (int?, bool, int)> cats = const {'economy': (300, true, 0)},
  DateTime? serverTime,
}) {
  final now = serverTime ?? _t0;
  return PickupEtaAnswer(
    serverTime: now,
    pollAfter: Duration(seconds: poll),
    staleAfter: Duration(seconds: stale),
    readings: {
      for (final e in cats.entries)
        e.key: PickupEtaReading(
          categoryId: e.key,
          etaSeconds: e.value.$1,
          live: e.value.$2,
          measuredAt: e.value.$2
              ? now.subtract(Duration(seconds: e.value.$3))
              : null,
        ),
    },
  );
}

const _a = GeoPoint(59.3326, 18.0649);
const _b = GeoPoint(59.3400, 18.0649);

void main() {
  group('poller', () {
    test('feature off: 0 requests', () {
      fakeAsync((async) {
        final source = _Source()..answer = _answer;
        final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
        p.sync(enabled: false, visible: true, pickup: _a);
        async.elapse(const Duration(minutes: 2));
        expect(source.asked, isEmpty);
        p.dispose();
      });
    });

    test('feature on: 1 request on open, the next after pollAfterSeconds', () {
      fakeAsync((async) {
        final source = _Source()..answer = () => _answer(poll: 20);
        final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
        p.sync(enabled: true, visible: true, pickup: _a);
        async.flushMicrotasks();
        expect(source.asked, hasLength(1));
        async.elapse(const Duration(seconds: 19));
        expect(source.asked, hasLength(1));
        async.elapse(const Duration(seconds: 1));
        expect(source.asked, hasLength(2));
        p.dispose();
      });
    });

    test('pollAfterSeconds is clamped to 5-60', () {
      expect(
        PickupEtaAnswer.parse({
          'serverTime': '2026-12-05T10:00:00Z',
          'pollAfterSeconds': 1,
          'staleAfterSeconds': 30,
          'categories': [],
        })!.pollAfter,
        const Duration(seconds: 5),
      );
      expect(
        PickupEtaAnswer.parse({
          'serverTime': '2026-12-05T10:00:00Z',
          'pollAfterSeconds': 600,
          'staleAfterSeconds': 30,
          'categories': [],
        })!.pollAfter,
        const Duration(seconds: 60),
      );
      final bad = PickupEtaAnswer.parse({
        'serverTime': '2026-12-05T10:00:00Z',
        'pollAfterSeconds': 12,
        'staleAfterSeconds': 30,
        'categories': [
          {'categoryId': 'a', 'etaSeconds': 60, 'source': 'live'},
          {'categoryId': 'b', 'etaSeconds': -5, 'source': 'estimate'},
          {
            'categoryId': 'c',
            'etaSeconds': 60,
            'source': 'gps',
            'measuredAt': '2026-12-05T10:00:00Z',
          },
          {
            'categoryId': 'd',
            'etaSeconds': null,
            'source': 'live',
            'measuredAt': '2026-12-05T10:00:00Z',
          },
        ],
      })!;
      expect(bad.readings.keys, ['d']);
    });

    test(
      '5 rapid rebuilds or resumes while a request is pending: 1 request',
      () {
        fakeAsync((async) {
          final source = _Source();
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          for (var i = 0; i < 5; i++) {
            p.sync(enabled: true, visible: true, pickup: _a);
            p.sync(enabled: true, visible: false, pickup: _a);
            p.sync(enabled: true, visible: true, pickup: _a);
          }
          async.flushMicrotasks();
          expect(source.asked, hasLength(1));
          p.dispose();
        });
      },
    );

    test(
      'pickup changed mid-request: the late answer is ignored, a new request goes out for the new point',
      () {
        fakeAsync((async) {
          final source = _Source();
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          p.sync(enabled: true, visible: true, pickup: _b);
          async.flushMicrotasks();
          expect(source.asked, [_a]);
          source.pending.first.complete(_answer());
          async.flushMicrotasks();
          expect(p.viewFor('economy'), isNull);
          expect(source.asked, [_a, _b]);
          source.pending.last.complete(
            _answer(cats: {'economy': (600, true, 0)}),
          );
          async.flushMicrotasks();
          expect(p.viewFor('economy')!.minutes, 10);
          p.dispose();
        });
      },
    );

    test(
      'covered, background or 5 minutes with no touch: no more requests; a touch or return resumes with 1 request',
      () {
        fakeAsync((async) {
          final source = _Source()..answer = _answer;
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          expect(source.asked, hasLength(1));
          p.sync(
            enabled: true,
            visible: false,
            pickup: _a,
          ); // covered or background
          async.elapse(const Duration(minutes: 2));
          expect(source.asked, hasLength(1));
          p.sync(enabled: true, visible: true, pickup: _a); // back
          async.flushMicrotasks();
          expect(source.asked, hasLength(2));
          async.elapse(const Duration(minutes: 5));
          final atIdle = source.asked.length;
          async.elapse(const Duration(minutes: 3));
          expect(source.asked, hasLength(atIdle));
          p.touch();
          async.flushMicrotasks();
          expect(source.asked, hasLength(atIdle + 1));
          p.touch();
          async.flushMicrotasks();
          expect(source.asked, hasLength(atIdle + 1));
          p.dispose();
        });
      },
    );

    test('429 with Retry-After 30: no request for 30 s', () {
      fakeAsync((async) {
        final source = _Source()
          ..fail = () => const ApiError(
            code: 'rate_limited',
            message: 'x',
            statusCode: 429,
            retryAfter: Duration(seconds: 30),
          );
        final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
        p.sync(enabled: true, visible: true, pickup: _a);
        async.flushMicrotasks();
        expect(source.asked, hasLength(1));
        async.elapse(const Duration(seconds: 29));
        expect(source.asked, hasLength(1));
        async.elapse(const Duration(seconds: 1));
        expect(source.asked, hasLength(2));
        p.dispose();
      });
    });

    test(
      '3 failures: the waits grow and the tiles fall back to the static pill',
      () {
        fakeAsync((async) {
          final source = _Source()..answer = _answer;
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          expect(p.viewFor('economy')?.live, isTrue);
          source.fail = () => const ApiError(
            code: 'unavailable',
            message: 'x',
            statusCode: 503,
          );
          final times = <Duration>[];
          var seen = source.asked.length;
          for (var s = 0; s < 200 && times.length < 4; s++) {
            async.elapse(const Duration(seconds: 1));
            if (source.asked.length != seen) {
              seen = source.asked.length;
              times.add(async.elapsed);
            }
          }
          final gaps = [
            for (var i = 1; i < times.length; i++) times[i] - times[i - 1],
          ];
          expect(gaps, [
            const Duration(seconds: 5),
            const Duration(seconds: 10),
            const Duration(seconds: 20),
          ]);
          expect(p.failing, isTrue);
          expect(p.viewFor('economy'), isNull);
          expect(p.anyLive, isFalse);
          p.dispose();
        });
      },
    );

    test('dispose mid-request: nothing updates and no timer remains', () {
      fakeAsync((async) {
        final source = _Source();
        final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
        var notified = 0;
        p.addListener(() => notified++);
        p.sync(enabled: true, visible: true, pickup: _a);
        async.flushMicrotasks();
        final before = notified;
        p.dispose();
        source.pending.single.complete(_answer());
        async.flushMicrotasks();
        expect(notified, before);
        expect(p.hasTimers, isFalse);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });

  group('Fable final read', () {
    test(
      'fix 1: pickup changed mid-request and that request FAILS: one request for the new point at once',
      () {
        fakeAsync((async) {
          for (final error in <Object>[
            const ApiError(code: 'unavailable', message: 'x', statusCode: 503),
            const ApiError(
              code: 'rate_limited',
              message: 'x',
              statusCode: 429,
              retryAfter: Duration(seconds: 30),
            ),
            StateError('network'),
          ]) {
            final source = _Source();
            final p = LiveEtaPoller(
              source: source,
              elapsed: () => async.elapsed,
            );
            p.sync(enabled: true, visible: true, pickup: _a);
            async.flushMicrotasks();
            p.sync(enabled: true, visible: true, pickup: _b);
            async.flushMicrotasks();
            expect(source.asked, [_a], reason: '$error');
            source.pending.first.completeError(error);
            async.flushMicrotasks();
            expect(source.asked, [_a, _b], reason: '$error');
            expect(
              p.failing,
              isFalse,
              reason: 'the old point\'s failure is dropped',
            );
            p.dispose();
          }
        });
      },
    );

    test(
      'fix 2: once polling stopped and the reading is stale, the tile shows the quote again',
      () {
        fakeAsync((async) {
          final source = _Source()
            ..answer = () =>
                _answer(stale: 30, cats: {'economy': (420, true, 0)});
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          expect(p.viewFor('economy')!.minutes, 7);
          // Still asking and stale (no answers): the number stays, no pulse.
          source.answer = null;
          source.fail = () => const ApiError(
            code: 'rate_limited',
            message: 'x',
            statusCode: 429,
            retryAfter: Duration(minutes: 10),
          );
          async.elapse(const Duration(seconds: 40));
          expect(
            p.viewFor('economy'),
            isA<LiveEtaView>()
                .having((v) => v.live, 'live', false)
                .having((v) => v.minutes, 'minutes', 7),
          );
          // Idle after 5 minutes untouched: the tile goes back to the quote (a re-quote's 9 min shows).
          async.elapse(const Duration(minutes: 5));
          expect(p.viewFor('economy'), isNull);
          // Covered: the same.
          p.touch();
          p.sync(enabled: true, visible: false, pickup: _a);
          expect(p.viewFor('economy'), isNull);
          p.dispose();
        });
      },
    );
  });

  group('live state', () {
    test(
      'a live reading is live; it stops at the exact moment its age passes staleAfterSeconds',
      () {
        fakeAsync((async) {
          final source = _Source()
            ..answer = () =>
                _answer(stale: 30, cats: {'economy': (300, true, 4)});
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          var notified = 0;
          p.addListener(() => notified++);
          p.sync(enabled: true, visible: false, pickup: _a);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          source.answer = null; // no more answers: the reading ages
          expect(p.viewFor('economy')!.live, isTrue);
          async.elapse(const Duration(seconds: 25)); // age 29 s
          expect(p.viewFor('economy')!.live, isTrue);
          final n = notified;
          async.elapse(
            const Duration(seconds: 1, milliseconds: 1),
          ); // age just over 30 s
          expect(p.viewFor('economy')!.live, isFalse);
          expect(
            notified,
            greaterThan(n),
            reason: 'the stale timer repaints the tile',
          );
          expect(p.viewFor('economy')!.minutes, 5, reason: 'the number stays');
          p.dispose();
        });
      },
    );

    test(
      'moving the wall clock by 1 hour changes nothing (age from serverTime and a monotonic clock)',
      () {
        fakeAsync((async) {
          final source = _Source()
            ..answer = () => _answer(
              stale: 30,
              cats: {'economy': (300, true, 4)},
              serverTime: DateTime.now().toUtc().add(const Duration(hours: 1)),
            );
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          expect(p.viewFor('economy')!.live, isTrue);
          expect(p.ageOf('economy'), const Duration(seconds: 4));
          p.dispose();
        });
      },
    );

    test('an estimate reading never pulses', () {
      fakeAsync((async) {
        final source = _Source()
          ..answer = () => _answer(cats: {'economy': (300, false, 0)});
        final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
        p.sync(enabled: true, visible: true, pickup: _a);
        async.flushMicrotasks();
        expect(p.viewFor('economy')!.live, isFalse);
        expect(p.anyLive, isFalse);
        p.dispose();
      });
    });

    test(
      'live with no free car: no minutes (today\'s text, no pill); the old number is not kept',
      () {
        fakeAsync((async) {
          final source = _Source()..answer = _answer;
          final p = LiveEtaPoller(source: source, elapsed: () => async.elapsed);
          p.sync(enabled: true, visible: true, pickup: _a);
          async.flushMicrotasks();
          expect(p.viewFor('economy')!.minutes, 5);
          source.answer = () => _answer(cats: {'economy': (null, true, 0)});
          async.elapse(const Duration(seconds: 12));
          expect(p.viewFor('economy')!.minutes, isNull);
          p.dispose();
        });
      },
    );
  });

  group('display rule (no flip-flop)', () {
    test('5→6→5→6: the shown minute never changes', () {
      final m = LiveEtaMinutes();
      expect([m.apply(5), m.apply(6), m.apply(5), m.apply(6)], [5, 5, 5, 5]);
    });
    test('5→6→6: changes on the second 6', () {
      final m = LiveEtaMinutes();
      expect([m.apply(5), m.apply(6), m.apply(6)], [5, 5, 6]);
    });
    test('5→8: changes at once', () {
      final m = LiveEtaMinutes();
      expect([m.apply(5), m.apply(8)], [5, 8]);
    });
    test('the first live value follows the rule against the quote minute', () {
      expect(LiveEtaMinutes().apply(6, baseline: 5), 5);
      expect(LiveEtaMinutes().apply(7, baseline: 5), 7);
    });
    test('the minutes use the quote rounding (one function)', () {
      expect(
        [
          RideQuote.minutesOf(0),
          RideQuote.minutesOf(60),
          RideQuote.minutesOf(61),
          RideQuote.minutesOf(299),
        ],
        [1, 1, 2, 5],
      );
      final quote = RideQuote(
        id: 'q',
        rideType: 'economy',
        totalMinor: 1,
        currency: 'SEK',
        expiresAt: DateTime.utc(2030),
        signedPayload: 'x',
        pickupEtaSeconds: 299,
      );
      expect(quote.pickupMinutes, RideQuote.minutesOf(299));
    });
  });
}
