import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';

/// Fable stream step 1: one settings stream at a time. An open in progress
/// is shared, a stream that opens after its watch moved on is listened to
/// and cancelled at once, and a replaced stream never acts again.
class _Opened {
  _Opened(this.zone);
  final String zone;
  final controller = StreamController<List<int>>();
  bool listened = false;
  bool cancelled = false;
  bool get open => listened && !cancelled;

  void send(Map<String, Object?> event) =>
      controller.add(utf8.encode('data: ${jsonEncode(event)}\n\n'));
}

class _Fake {
  _Fake(this.async);
  final FakeAsync async;

  /// Per stream request (by index): the delay before it answers, null for
  /// never; and its status.
  final Map<int, Duration?> delays = {};
  final Map<int, int> statuses = {};
  final List<_Opened> requests = [];
  int configReads = 0;
  int configStatus = 200;

  int get openStreams => requests.where((r) => r.open).length;

  late final ApiRiderConfigRepository repo = ApiRiderConfigRepository(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.movera.invalid',
      ),
      client: MockClient.streaming((request, _) async {
        if (request.url.path.endsWith('/stream')) {
          final index = requests.length;
          final opened = _Opened(request.url.queryParameters['zoneId']!);
          opened.controller.onListen = () => opened.listened = true;
          opened.controller.onCancel = () => opened.cancelled = true;
          requests.add(opened);
          final delay = delays.containsKey(index)
              ? delays[index]
              : const Duration(seconds: 1);
          if (delay == null) return Completer<http.StreamedResponse>().future;
          await Future<void>.delayed(delay);
          final status = statuses[index] ?? 200;
          if (status != 200) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('{}')),
              status,
              headers: {'retry-after': '40'},
            );
          }
          return http.StreamedResponse(opened.controller.stream, 200);
        }
        configReads++;
        return http.StreamedResponse(
          Stream.value(utf8.encode('{}')),
          configStatus,
        );
      }),
      tokens: MemoryTokenStore()..save(access: 'a', refresh: 'r'),
      requestTimeout: const Duration(seconds: 10),
    ),
    cache: MemoryRiderConfigCache(),
    random: math.Random(7),
  );
}

void main() {
  const s = Duration(seconds: 1);

  test('1. five quick resumes during a pending open: one stream', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = const Duration(seconds: 3);
      f.repo.watch('Z001');
      async.elapse(const Duration(milliseconds: 100));
      for (var i = 0; i < 5; i++) {
        f.repo.resumeWatch();
        async.elapse(const Duration(milliseconds: 100));
      }
      async.elapse(const Duration(seconds: 5));
      expect(f.requests, hasLength(1));
      expect(f.openStreams, 1);
      f.repo.dispose();
    });
  });

  test('2. watch + resume + watch, same zone, pending open: one stream', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = const Duration(seconds: 3);
      f.repo.watch('Z001');
      async.elapse(const Duration(milliseconds: 100));
      f.repo.resumeWatch();
      async.elapse(const Duration(milliseconds: 100));
      f.repo.watch('Z001');
      async.elapse(const Duration(seconds: 5));
      expect(f.openStreams, 1);
      f.repo.dispose();
    });
  });

  test('3. zone change during a pending open: only B stays open', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = const Duration(seconds: 3);
      f.repo.watch('A');
      async.elapse(const Duration(milliseconds: 100));
      f.repo.watch('B');
      async.elapse(const Duration(seconds: 5));
      expect(f.openStreams, 1);
      expect(f.requests.where((r) => r.open).single.zone, 'B');
      final a = f.requests.firstWhere((r) => r.zone == 'A');
      expect(a.listened, isTrue);
      expect(a.cancelled, isTrue);
      f.repo.dispose();
    });
  });

  test('4. dispose during a pending open: no stream stays open', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = const Duration(seconds: 3);
      f.repo.watch('Z001');
      async.elapse(const Duration(milliseconds: 100));
      f.repo.dispose();
      async.elapse(const Duration(seconds: 5));
      expect(f.openStreams, 0);
    });
  });

  test('5. watch stopped by a 401 during a pending open: no stream', () {
    fakeAsync((async) {
      final f = _Fake(async)
        ..delays[0] = const Duration(seconds: 3)
        ..delays[1] = const Duration(milliseconds: 10)
        ..statuses[1] = 401
        ..configStatus = 401;
      f.repo.watch('A');
      async.elapse(const Duration(milliseconds: 100));
      // B's stream and document are refused: the watch stops (sign-out).
      f.repo.watch('B');
      async.elapse(const Duration(seconds: 5));
      expect(f.repo.activeZoneId, isNot('B'));
      expect(f.openStreams, 0);
      f.repo.dispose();
    });
  });

  test('6. the reconnect timer fires during a pending open: one stream', () {
    fakeAsync((async) {
      final f = _Fake(async)
        ..delays[0] = const Duration(seconds: 3)
        ..delays[1] = const Duration(seconds: 10);
      f.repo.watch('Z001');
      async.elapse(s);
      f.repo.resumeWatch();
      async.elapse(const Duration(seconds: 3));
      // The first stream ends: a reconnect waits ~5 s.
      unawaited(f.requests[0].controller.close());
      async.elapse(const Duration(seconds: 30));
      expect(f.openStreams, 1);
      f.repo.dispose();
    });
  });

  test('7. a replaced stream neither refreshes nor reconnects', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = const Duration(seconds: 3);
      f.repo.watch('Z001');
      async.elapse(const Duration(milliseconds: 100));
      f.repo.resumeWatch();
      async.elapse(const Duration(seconds: 5));
      // Whatever stream the repository moved past must not act.
      final active = f.requests.last;
      final old = f.requests.where((r) => !identical(r, active)).toList();
      if (old.isEmpty) {
        // One open shared: replace it with a resume on a live stream.
        f.repo.resumeWatch();
        async.elapse(const Duration(seconds: 3));
        old.add(f.requests.first);
      }
      final reads = f.configReads;
      final opens = f.requests.length;
      for (final o in old) {
        o.send({'kind': 'config_published', 'version': 99});
      }
      async.elapse(s);
      expect(f.configReads, reads, reason: 'an orphan does not refresh');
      for (final o in old) {
        unawaited(o.controller.close());
      }
      async.elapse(const Duration(seconds: 70));
      expect(f.requests, hasLength(opens), reason: 'no reconnect');
      f.repo.dispose();
    });
  });

  test('8. a superseded open that fails later: no reconnect, no backoff', () {
    fakeAsync((async) {
      final f = _Fake(async)
        ..delays[0] = const Duration(seconds: 3)
        ..statuses[0] = 503;
      f.repo.watch('A');
      async.elapse(const Duration(milliseconds: 100));
      f.repo.watch('B');
      async.elapse(const Duration(seconds: 70));
      expect(f.requests, hasLength(2));
      expect(f.openStreams, 1);
      // Failures untouched and no Retry-After kept: the first wait is ~5 s.
      expect(f.repo.nextRetryWait(), lessThan(const Duration(seconds: 6)));
      f.repo.dispose();
    });
  });

  test('9. a stuck open times out; a later resume opens one stream', () {
    fakeAsync((async) {
      final f = _Fake(async)..delays[0] = null;
      f.repo.watch('Z001');
      async.elapse(const Duration(seconds: 11));
      expect(f.openStreams, 0);
      async.elapse(const Duration(seconds: 10));
      f.repo.resumeWatch();
      async.elapse(const Duration(seconds: 5));
      expect(f.openStreams, 1);
      f.repo.dispose();
    });
  });

  group('10. kept behaviour', () {
    test('a resume with a live stream replaces it with one new one', () {
      fakeAsync((async) {
        final f = _Fake(async);
        f.repo.watch('Z001');
        async.elapse(const Duration(seconds: 2));
        f.repo.resumeWatch();
        async.elapse(const Duration(seconds: 2));
        expect(f.requests, hasLength(2));
        expect(f.requests[0].cancelled, isTrue);
        expect(f.openStreams, 1);
        f.repo.dispose();
      });
    });

    test('a resume during a backoff wait keeps the wait', () {
      fakeAsync((async) {
        final f = _Fake(async)..statuses[0] = 503;
        f.repo.watch('Z001');
        async.elapse(const Duration(seconds: 2));
        f.repo.resumeWatch();
        async.elapse(const Duration(seconds: 2));
        expect(f.requests, hasLength(1));
        f.repo.dispose();
      });
    });

    test('each event triggers exactly one refresh', () {
      fakeAsync((async) {
        final f = _Fake(async);
        f.repo.watch('Z001');
        async.elapse(const Duration(seconds: 2));
        final reads = f.configReads;
        f.requests.single.send({'kind': 'config_published', 'version': 99});
        async.elapse(s);
        expect(f.configReads, reads + 1);
        f.repo.dispose();
      });
    });
  });
}
