// Row L-DRIVER-LOAD-FAILED-UNCAUGHT, rider half: the app closes the ride's
// live stream (the ride screen goes, a silent line, a stream that opened too
// late) and the browser then says that its last read failed ("Load failed"
// in Safari, "network error" in Chrome). On the web the closing itself
// carries that error (package:http's browser client reads the body in an
// async* function), and nobody caught it. Nobody listens any more, so it is
// nothing to tell. Mirrors the driver's test/live/closed_stream_error_test.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';

/// Streams like the browser's: one read is always waiting, and the line's
/// end fails it.
class _Browser extends http.BaseClient {
  final reads = <Completer<List<int>>>[];

  /// When set, the stream answers only once this completes.
  Completer<void>? holdStream;

  /// When true, the body's first read is already waiting when it opens
  /// (a stream closed at once still carries that read's failure).
  bool readFirst = false;

  Stream<List<int>> _body() async* {
    if (!readFirst) yield ': open\n\n'.codeUnits;
    final read = Completer<List<int>>();
    reads.add(read);
    yield await read.future;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.endsWith('/events') || path.endsWith('/stream')) {
      await holdStream?.future;
      return http.StreamedResponse(_body(), 200);
    }
    return http.StreamedResponse(Stream.value('{}'.codeUnits), 503);
  }

  void lineGoes() {
    for (final read in reads.where((r) => !r.isCompleted).toList()) {
      read.completeError(http.ClientException('Load failed'));
    }
  }
}

const _env = AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid');

/// The errors nobody caught while [work] ran.
Future<List<Object>> _uncaught(
  Future<void> Function(_Browser browser) work,
) async {
  final errors = <Object>[];
  final done = Completer<void>();
  runZonedGuarded(() async {
    try {
      await work(_Browser());
    } finally {
      done.complete();
    }
  }, (error, _) => errors.add(error));
  await done.future;
  await _turns();
  return errors;
}

Future<void> _turns() => Future<void>.delayed(const Duration(milliseconds: 20));

ApiRideRealtime _realtime(
  _Browser browser, {
  Duration silence = const Duration(hours: 1),
}) => ApiRideRealtime(
  api: ApiClient(client: browser, env: _env),
  followStream: true,
  pollInterval: const Duration(hours: 1),
  streamRetryWait: const Duration(hours: 1),
  streamSilenceLimit: silence,
);

void main() {
  test('the ride stream, closed when the ride screen goes', () async {
    expect(
      await _uncaught((browser) async {
        final realtime = _realtime(browser);
        final sub = realtime.subscribe('ride-1').listen((_) {});
        await _turns();
        expect(browser.reads, hasLength(1));
        expect(realtime.isStreamUp('ride-1'), isTrue);
        await sub.cancel();
        realtime.unsubscribe();
        browser.lineGoes();
        realtime.dispose();
      }),
      isEmpty,
    );
  });

  test('a stream that opens after the screen went is closed quietly', () async {
    expect(
      await _uncaught((browser) async {
        browser
          ..holdStream = Completer<void>()
          ..readFirst = true;
        final realtime = _realtime(browser);
        final sub = realtime.subscribe('ride-1').listen((_) {});
        await _turns();
        await sub.cancel();
        realtime.unsubscribe();
        browser.holdStream!.complete();
        await _turns();
        // The closing waits on that read; the line's end fails it.
        browser.lineGoes();
        await _turns();
        expect(browser.reads, hasLength(1));
        realtime.dispose();
      }),
      isEmpty,
    );
  });

  test('a silent line, closed by the watchdog', () async {
    expect(
      await _uncaught((browser) async {
        final realtime = _realtime(
          browser,
          silence: const Duration(milliseconds: 30),
        );
        final sub = realtime.subscribe('ride-1').listen((_) {});
        await _turns();
        expect(browser.reads, hasLength(1));
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(realtime.isStreamUp('ride-1'), isFalse);
        browser.lineGoes();
        await sub.cancel();
        realtime.unsubscribe();
        realtime.dispose();
      }),
      isEmpty,
    );
  });

  // The settings stream (GET /rider/config/stream), as the driver's.
  group('the settings stream', () {
    ApiRiderConfigRepository config(_Browser browser) =>
        ApiRiderConfigRepository(
          api: ApiClient(client: browser, env: _env),
          cache: _NoCache(),
          retryAfter: const Duration(hours: 1),
          retryMax: const Duration(hours: 1),
        );

    test('closed when the app goes (dispose)', () async {
      expect(
        await _uncaught((browser) async {
          final repo = config(browser);
          unawaited(repo.watch('se-sto'));
          await _turns();
          expect(browser.reads, hasLength(1));
          repo.dispose();
          browser.lineGoes();
        }),
        isEmpty,
      );
    });

    test('closed when the zone changes', () async {
      expect(
        await _uncaught((browser) async {
          final repo = config(browser);
          unawaited(repo.watch('se-sto'));
          await _turns();
          expect(browser.reads, hasLength(1));
          final moved = repo.watch('fr-par');
          browser.lineGoes();
          await moved;
          await _turns();
          repo.dispose();
          browser.lineGoes();
        }),
        isEmpty,
      );
    });

    test('closed and opened again when the app comes back', () async {
      expect(
        await _uncaught((browser) async {
          final repo = config(browser);
          unawaited(repo.watch('se-sto'));
          await _turns();
          expect(browser.reads, hasLength(1));
          unawaited(repo.resumeWatch());
          await _turns();
          browser.lineGoes();
          await _turns();
          repo.dispose();
          browser.lineGoes();
        }),
        isEmpty,
      );
    });

    test('a stream that opens after the app went is closed quietly', () async {
      expect(
        await _uncaught((browser) async {
          browser.holdStream = Completer<void>();
          final repo = config(browser);
          unawaited(repo.watch('se-sto'));
          await _turns();
          repo.dispose();
          browser.holdStream!.complete();
          await _turns();
          browser.lineGoes();
        }),
        isEmpty,
      );
    });
  });
}

class _NoCache implements RiderConfigCache {
  @override
  Future<Map<String, Object?>?> read(String zoneId) async => null;

  @override
  Future<void> write(String zoneId, Map<String, Object?> document) async {}
}
