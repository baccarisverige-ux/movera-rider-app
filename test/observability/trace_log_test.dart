import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

/// Contract v0.18.193 (`contract.json#diagnosticTrace`; owner 2026-11-29 "I
/// want bug log for each functionality of both apps"): the scrubber (the
/// shared fixture), the ring buffer and its file, the ride steps from the
/// network, the sending triggers and limits, and the radar "sound without
/// tap" detector (Rules audits/radar-audit-2026-11-29.md). Rule 36: fails on
/// main (there is no trace_log.dart).
void main() {
  final fixture =
      jsonDecode(
            File('contracts/fixtures/diagnostic_trace.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final at = DateTime.utc(2026, 11, 29, 10);

  group('scrubber (fixtures/diagnostic_trace.json)', () {
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'], () {
        final input = c['in'] as Map<String, dynamic>;
        final e = TraceScrub.event(
          input['a'] as String,
          input['n'] as String,
          Map<String, Object?>.from(input['f'] as Map),
          at: at,
          m: 5,
        );
        final out = c['out'] as Map<String, dynamic>?;
        if (out == null) return expect(e, isNull);
        final f = Map<String, Object?>.from(out['f'] as Map);
        if (f['tripId'] == 'h:HASH') {
          f['tripId'] = TraceScrub.hash(
            (input['f'] as Map)['tripId'] as String,
          );
        }
        expect(e!.a, out['a']);
        expect(e.n, out['n']);
        expect(e.f, f);
      });
    }

    test('a name or address in any value never passes', () {
      final f = TraceScrub.fields({
        'type': 'Anna Svensson',
        'route': 'Drottninggatan 5, Stockholm',
        'kind': '+46 70 174 06 08',
        'state': 'anna@example.se',
        'code': '18.0686',
        'ms': 46701740608,
      });
      expect(f, isEmpty);
    });

    test('hash is h: + 8 hex and the same as the server', () {
      expect(TraceScrub.hash('driver:drv_trace1'), matches(r'^h:[0-9a-f]{8}$'));
      expect(TraceScrub.hash('abc'), 'h:ba7816bf'); // sha-256("abc")
    });
  });

  group('ring buffer', () {
    test('keeps the last 300 events and survives a restart in its file', () {
      final files = <String, String>{};
      var ms = 0;
      final log = TraceLog(clock: () => at, monotonic: () => ms++);
      log.attachFile((n) => files[n], (n, t) => files[n] = t);
      for (var i = 0; i < 305; i++) {
        log.record('screen', 'shown', {'route': '/r$i'});
      }
      expect(log.events, hasLength(300));
      expect(log.events.first.f['route'], '/r5');
      log.lifecycle('paused'); // saves at once
      final next = TraceLog(clock: () => at)
        ..attachFile((n) => files[n], (n, t) => files[n] = t);
      expect(next.events, hasLength(300));
      expect(next.events.last.a, 'app');
      expect(next.events.last.n, 'paused');
    });

    test('an unknown area is not kept', () {
      final log = TraceLog(clock: () => at);
      log.record('gps', 'fix', {'lat': 59.3});
      expect(log.events, isEmpty);
    });
  });

  group('network and the ride lifecycle', () {
    test(
      'a call keeps method, template, status, ms and names the ride step',
      () {
        final log = TraceLog(clock: () => at);
        log.net('POST', '/api/v1/trips/trp_01JB2Z3Y4X/cancel', 200, 120);
        log.net('POST', '/api/v1/offers/off_8f2c1a99/accept', 409, 80);
        log.net('GET', '/api/v1/driver/profile', 'timeout', 10000);
        final names = [for (final e in log.events) '${e.a}.${e.n}'];
        expect(names, [
          'net.call',
          'ride.cancel',
          'net.error',
          'ride.accept',
          'net.error',
        ]);
        expect(log.events.first.f, {
          'method': 'POST',
          'route': '/api/v1/trips/:id/cancel',
          'status': 200,
          'ms': 120,
        });
        expect(log.events[3].f['result'], 'failed');
      },
    );

    test('every ride step of the contract has a call', () {
      final steps = {
        rideStepFor('POST', '/api/v1/quotes'),
        rideStepFor('POST', '/api/v1/trips'),
        rideStepFor('POST', '/trips/:id/keep-waiting'),
        rideStepFor('POST', '/offers/:id/accept'),
        rideStepFor('POST', '/offers/:id/decline'),
        rideStepFor('POST', '/trips/:id/arrive'),
        rideStepFor('POST', '/trips/:id/pin/verify'),
        rideStepFor('POST', '/trips/:id/start'),
        rideStepFor('POST', '/driver/trips/:id/stops/:id/arrive'),
        rideStepFor('POST', '/trips/:id/complete'),
        rideStepFor('POST', '/trips/:id/rating'),
        rideStepFor('POST', '/trips/:id/cancel'),
        rideStepFor('POST', '/trips/:id/upgrade'),
        rideStepFor('POST', '/trips/:id/raise-price'),
        rideStepFor('POST', '/trips/:id/no-show'),
        rideStepFor('POST', '/driver/reservations/:id/accept'),
      };
      expect(
        steps,
        containsAll(<String>[
          'quote',
          'book',
          'search',
          'accept',
          'decline',
          'arrived',
          'pin',
          'start',
          'stop',
          'end',
          'rating',
          'cancel',
          'upgrade',
          'raise_price',
          'no_show',
          'scheduled',
        ]),
      );
      expect(rideStepFor('GET', '/trips/:id'), isNull);
    });
  });

  group('radar "sound without tap" detector', () {
    for (final c
        in (fixture['suspicious'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'], () {
        final d = SuspiciousSoundDetector();
        String? hit;
        for (final raw in (c['events'] as List).cast<Map<String, dynamic>>()) {
          hit ??= d.check(
            TraceEvent(
              at,
              raw['m'] as int,
              raw['a'] as String,
              raw['n'] as String,
              Map<String, Object>.from((raw['f'] as Map?) ?? const {}),
            ),
          );
        }
        expect(hit != null, c['suspicious']);
      });
    }

    test('the radar_on sound 1 s after resume with no tap sends a trace', () {
      final sent = <Map<String, Object?>>[];
      var ms = 0;
      final log = TraceLog(clock: () => at, monotonic: () => ms)
        ..sender = sent.add;
      ms = 1000;
      log.lifecycle('resumed');
      ms = 2000;
      log.sound(
        'play',
        'sounds/radar_on_clean.mp3',
        caller: 'OnlineSwitchSound',
      );
      ms = 2010;
      log.sound('player_state', 'sounds/radar_on_clean.mp3', state: 'playing');
      expect(sent, hasLength(1));
      expect(sent.single['reason'], 'suspicious');
      expect(sent.single['detail'], 'radar_on_no_tap');
      expect(sent.single['kind'], 'trace');
      final events = sent.single['events']! as List;
      expect((events.last as Map)['n'], 'suspicious');
      expect(((events.last as Map)['f'] as Map)['sinceResumeMs'], 1000);
    });

    test('after a go-online tap the same sound is not suspicious', () {
      final sent = <Map<String, Object?>>[];
      var ms = 0;
      final log = TraceLog(clock: () => at, monotonic: () => ms)
        ..sender = sent.add;
      log.lifecycle('resumed');
      ms = 300;
      log.online('go_online_tap', 'tap');
      ms = 1700;
      log.sound('play', 'sounds/radar_on_clean.mp3');
      expect(sent, isEmpty);
    });
  });

  group('sending', () {
    test(
      'an error sends; limits: 1 per 60 s (error may skip once), 20 per hour',
      () {
        var now = at;
        final sent = <Map<String, Object?>>[];
        final log = TraceLog(clock: () => now)..sender = sent.add;
        log.record('app', 'start');
        log.onErrorReported();
        expect(sent.single['reason'], 'error');
        log.onErrorReported(); // skips the 60 s wait once
        log.onErrorReported(); // not again
        expect(sent, hasLength(2));
        for (var i = 0; i < 30; i++) {
          now = now.add(const Duration(seconds: 61));
          log.onErrorReported();
        }
        expect(sent, hasLength(20));
      },
    );

    test('the global switch off sends nothing', () {
      final sent = <Map<String, Object?>>[];
      final log = TraceLog(clock: () => at)
        ..sender = sent.add
        ..applySwitch(const TraceSwitch(enabled: false));
      log.onErrorReported();
      expect(sent, isEmpty);
    });

    test('the person switch on: going to the background sends', () {
      final sent = <Map<String, Object?>>[];
      final log = TraceLog(clock: () => at)
        ..sender = sent.add
        ..applySwitch(
          TraceSwitch.fromJson({
            'enabled': true,
            'on': true,
            'until': '2026-11-30T10:00:00Z',
            'everyMinutes': 10,
          }),
        );
      log.lifecycle('paused');
      expect(sent.single['reason'], 'switch');
      expect(sent.single['detail'], 'background');
      log.dispose();
    });

    test('the person switch off: going to the background sends nothing', () {
      final sent = <Map<String, Object?>>[];
      final log = TraceLog(clock: () => at)..sender = sent.add;
      log.lifecycle('paused');
      expect(sent, isEmpty);
    });

    test('a body is cut to maxBodyBytes, oldest first', () {
      final log = TraceLog(clock: () => at, maxBodyBytes: 4000);
      for (var i = 0; i < 300; i++) {
        log.net('GET', '/api/v1/driver/profile', 200, i);
      }
      final body = log.body('error');
      expect(utf8.encode(jsonEncode(body)).length, lessThanOrEqualTo(4000));
      final events = body['events']! as List;
      expect(((events.last as Map)['f'] as Map)['ms'], 299);
    });
  });
}
