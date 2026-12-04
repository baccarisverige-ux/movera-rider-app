import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/sentry_allow.dart';
import 'package:movera_rider/core/observability/sentry_extras.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:movera_rider/core/observability/trace_log.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.201 (`contract.json#sentryTest`; owner 2026-12-04, Rules
/// plan/sentry-check-2026-12-04.md): the admin's one-shot test event, the
/// opt-in handled network errors (rate-limited, no PII) and the release DSN
/// check. Rule 36: fails before — sentry_extras.dart, SentryStarter
/// readAnswer / onAnswer, TraceLog.netErrorHook and
/// tool/check_sentry_dsn.sh do not exist.
final Map<String, dynamic> _contract =
    jsonDecode(File('contracts/contract.json').readAsStringSync())
        as Map<String, dynamic>;

/// The release workflows (data, read outside the test bodies).
final Map<String, String> _releaseWorkflows = {
  for (final f in const [
    'ios-testflight.yml',
    'android-release-signing.yml',
    'publish-web-live.yml',
  ])
    f: File('.github/workflows/$f').readAsStringSync(),
};

const _dsn = 'https://k@o1.ingest.de.sentry.io/1';

void main() {
  final st = _contract['sentryTest'] as Map<String, dynamic>;

  test('the fixed texts match the contract and are allowed messages', () {
    expect(sentryTestMessage, st['testMessage']);
    expect(
      sentryNetErrorMessages,
      (st['netErrors'] as Map<String, dynamic>)['kinds'],
    );
    final allow =
        ((_contract['sentry'] as Map<String, dynamic>)['allow']
                as Map<String, dynamic>)['messages']
            as List;
    for (final m in [sentryTestMessage, ...sentryNetErrorMessages.values]) {
      expect(allow, contains(m));
      expect(sentryAllowedMessages, contains(m));
      expect(sentrySafeMessage(m), m);
    }
  });

  test('switch answer: netErrors and testId only while on', () {
    final a = SentrySwitchAnswer.fromJson({
      'on': true,
      'netErrors': true,
      'testId': '0123456789abcdef',
    })!;
    expect([a.on, a.netErrors, a.testId], [true, true, '0123456789abcdef']);
    final off = SentrySwitchAnswer.fromJson({
      'on': false,
      'netErrors': true,
      'testId': '0123456789abcdef',
    })!;
    expect([off.on, off.netErrors, off.testId], [false, false, null]);
    expect(
      SentrySwitchAnswer.fromJson({'on': true, 'testId': 'NOT-HEX'})!.testId,
      isNull,
    );
    expect(SentrySwitchAnswer.fromJson('x'), isNull);
  });

  test(
    'the test event is sent ONCE per new testId, only once started',
    () async {
      final sent = <String>[];
      final tests = SentryTestSender((m) async => sent.add(m));
      var answer = const SentrySwitchAnswer(
        on: true,
        testId: '0123456789abcdef',
      );
      late final SentryStarter s;
      s = SentryStarter(
        dsn: _dsn,
        readSwitch: () async => throw StateError('readAnswer is used'),
        readAnswer: () async => answer,
        init: () async {},
        close: () async {},
        onAnswer: (a) async {
          if (s.started) await tests.maybeSend(a.testId);
        },
      );
      await s.check();
      await s.check();
      expect(sent, [sentryTestMessage]);
      answer = const SentrySwitchAnswer(on: true, testId: 'fedcba9876543210');
      await s.check();
      expect(sent, [sentryTestMessage, sentryTestMessage]);
      answer = const SentrySwitchAnswer(on: false);
      await s.check();
      expect(s.started, isFalse);
    },
  );

  test('network-error kinds: never 4xx, never cancelled', () {
    expect(sentryNetErrorKind(500), 'server');
    expect(sentryNetErrorKind(503), 'server');
    for (final c in [400, 401, 404, 409, 422, 429, 200]) {
      expect(sentryNetErrorKind(c), isNull);
    }
    expect(sentryNetErrorKind('timeout'), 'timeout');
    expect(
      sentryNetErrorKind('offline', const SocketException('x')),
      'connection',
    );
    expect(sentryNetErrorKind('offline', const HandshakeException('x')), 'tls');
    expect(sentryNetErrorKind('offline', StateError('x')), 'other');
    expect(sentryNetErrorKind('cancelled'), isNull);
  });

  test('rate limit: 1 per kind per 5 minutes, 10 per hour; off = nothing', () {
    var now = DateTime.utc(2026, 12, 4, 10);
    final sent = <List<Object?>>[];
    final r = SentryNetErrorReporter(
      clock: () => now,
      send: (msg, method, route, code) async =>
          sent.add([msg, method, route, code]),
    );
    expect(r.report('GET', '/api/v1/trips/:id', 503), isFalse);
    r.enabled = true;
    expect(r.report('get', '/api/v1/trips/:id?q=Anna', 503), isTrue);
    expect(r.report('GET', '/api/v1/trips/:id', 502), isFalse);
    expect(r.report('GET', '/api/v1/trips/:id', 'timeout'), isTrue);
    expect(r.report('GET', '/api/v1/trips/:id', 404), isFalse);
    expect(sent.first, [
      'Network error: server',
      'GET',
      '/api/v1/trips/:id',
      503,
    ]);
    now = now.add(const Duration(minutes: 5));
    expect(r.report('GET', '/x', 500), isTrue);
    // 10 per hour: 3 sent so far; 7 more over the next 40 minutes.
    for (var i = 0; i < 7; i++) {
      now = now.add(const Duration(minutes: 5));
      expect(r.report('GET', '/x', 500), isTrue);
    }
    now = now.add(const Duration(minutes: 5));
    expect(r.report('GET', '/x', 500), isFalse, reason: '10 in the hour');
    now = now.add(const Duration(minutes: 30));
    expect(r.report('GET', '/x', 500), isTrue);
  });

  test('TraceLog.net calls the hook with the route template only', () {
    final log = TraceLog();
    final seen = <List<Object?>>[];
    log.netErrorHook = (m, route, status, error) =>
        seen.add([m, route, status, error]);
    log.net('GET', '/api/v1/riders/rdr_8f2a91c4/trips', 200, 12);
    log.net('GET', '/api/v1/riders/rdr_8f2a91c4/trips', 503, 12);
    final err = StateError('boom');
    log.net('POST', '/api/v1/trips', 'offline', 12, error: err);
    expect(seen, hasLength(2));
    expect(seen[0][1], isNot(contains('rdr_8f2a91c4')));
    expect(seen[1], ['POST', '/api/v1/trips', 'offline', err]);
  });

  test(
    'through the real SDK hooks: the fixed texts arrive, the route is a template',
    () async {
      final transport = _CaptureTransport();
      late SentryOptions options;
      await Sentry.init((o) {
        options = o;
        o.dsn = _dsn;
        o.transport = transport;
        applySentryAllowlist(o, role: 'rider', userId: () async => 'usr_1');
      });
      await SentryTestSender(
        (m) => Sentry.captureMessage(m, level: SentryLevel.info),
      ).maybeSend('0123456789abcdef');
      final r = SentryNetErrorReporter(
        send: (msg, method, route, code) async {
          await Sentry.addBreadcrumb(
            Breadcrumb.http(
              url: Uri.parse(route),
              method: method,
              statusCode: code,
            ),
          );
          await Sentry.captureMessage(msg, level: SentryLevel.warning);
        },
      )..enabled = true;
      r.report('GET', '/api/v1/riders/rdr_8f2a91c4/trips?q=Anna', 503);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await Sentry.close();
      final wire = StringBuffer();
      for (final e in transport.envelopes) {
        final bytes = <int>[];
        await for (final chunk in e.envelopeStream(options)) {
          bytes.addAll(chunk);
        }
        wire.write(utf8.decode(bytes));
      }
      final text = wire.toString();
      expect(text, contains(sentryTestMessage));
      expect(text, contains('Network error: server'));
      expect(text, isNot(contains('rdr_8f2a91c4')));
      expect(text, isNot(contains('Anna')));
    },
  );

  test('release DSN check: trims, validates, never prints', () async {
    Future<ProcessResult> run(String mode, String dsn) => Process.run(
      'sh',
      ['tool/check_sentry_dsn.sh', mode],
      environment: {
        'SENTRY_DSN': dsn,
        'GITHUB_EVENT_NAME': 'workflow_dispatch',
      },
    );
    final good =
        'https://${'a' * 32}@o4512531880280064.ingest.de.sentry.io/4512531916521552';
    expect((await run('release', ' $good\n')).exitCode, 0);
    expect((await run('release', '')).exitCode, isNot(0));
    expect((await run('test', '')).exitCode, 0);
    final bad = await run('test', 'https://abc@o1.ingest.sentry.io/1');
    expect(bad.exitCode, isNot(0));
    expect('${bad.stdout}${bad.stderr}', isNot(contains('abc@')));
    expect((await run('release', 'sntrys_token')).exitCode, isNot(0));
  });

  test('release workflows run the DSN check and pass the trimmed DSN', () {
    for (final MapEntry(key: f, value: y) in _releaseWorkflows.entries) {
      expect(y, contains('sh tool/check_sentry_dsn.sh release'), reason: f);
      expect(y, isNot(contains(r'SENTRY_DSN="${SENTRY_DSN:-}"')), reason: f);
    }
  });
}

class _CaptureTransport implements Transport {
  final envelopes = <SentryEnvelope>[];

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    envelopes.add(envelope);
    return SentryId.newId();
  }
}
