import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/sentry_allow.dart';
import 'package:movera_rider/core/observability/sentry_scrub.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry`; owner 2026-12-02 "Yes, add
/// Sentry", never a name, phone, e-mail or address; Fable round 2: one rule
/// set for all clients, nothing starts from a kept answer, off closes).
/// Rule 36: fails before — scrubSentryValue, scrubSentryException,
/// SentryStarter.check and applySentryIdentity do not exist.
/// The contract's adversarial fixture (data, not source; loaded outside the
/// test bodies).
final Map<String, dynamic> _adversarial =
    jsonDecode(
          File('contracts/fixtures/sentry_adversarial.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  final fixture =
      jsonDecode(
            File('contracts/fixtures/sentry_scrub.json').readAsStringSync(),
          )
          as Map<String, dynamic>;

  group('scrub (fixtures/sentry_scrub.json)', () {
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test(c['in'] as String, () {
        expect(scrubSentryText(c['in'] as String), c['out']);
      });
    }
    test('deep values and exception values', () {
      for (final v
          in (fixture['values'] as List).cast<Map<String, dynamic>>()) {
        expect(scrubSentryValue(v['in']), v['out']);
      }
      for (final e
          in (fixture['exceptions'] as List).cast<Map<String, dynamic>>()) {
        expect(
          scrubSentryException(e['type'] as String, e['value'] as String),
          e['out'],
        );
      }
    });
  });

  test(
    'scrubSentryEvent: user { id } only; text, crumbs, extra, tags scrubbed; request dropped',
    () {
      final event = SentryEvent(
        message: SentryMessage('mail anna@example.se'),
        transaction: '/search?q=Anna',
        user: SentryUser(
          id: 'rdr_8f2a91c4',
          email: 'a@b.se',
          username: 'Anna',
          ipAddress: '1.2.3.4',
        ),
        exceptions: [
          SentryException(type: 'StateError', value: 'phone +46701234567'),
          SentryException(type: 'FormatException', value: '{"name":"Anna"}'),
        ],
        breadcrumbs: [
          Breadcrumb(message: 'name: Anna', data: {'email': 'a@b.se', 'n': 3}),
        ],
        // ignore: deprecated_member_use
        extra: {'first_name': 'Anna', 'note': '+33612345678'},
        tags: {'where': 'pos 59.33258,18.06490', 'riderName': 'Anna'},
        request: SentryRequest(url: 'https://x', cookies: 'c'),
      );
      final out = scrubSentryEvent(event);
      expect(out.user?.id, 'rdr_8f2a91c4');
      expect(out.user?.email, isNull);
      expect(out.user?.username, isNull);
      expect(out.user?.ipAddress, isNull);
      expect(out.message?.formatted, 'mail [email]');
      expect(out.transaction, '/search');
      expect(out.exceptions![0].value, 'phone [phone]');
      expect(out.exceptions![1].value, '[redacted]');
      expect(out.breadcrumbs!.single.message, 'name: [redacted]');
      expect(out.breadcrumbs!.single.data, {'email': '[redacted]', 'n': 3});
      // ignore: deprecated_member_use
      expect(out.extra, {'first_name': '[redacted]', 'note': '[phone]'});
      expect(out.tags, {'where': 'pos [geo]', 'riderName': '[redacted]'});
      expect(out.request, isNull);
    },
  );

  test(
    'the options: no PII, traces 0.1 scrubbed, native crashes and hangs, environment, role, fresh user id',
    () async {
      final o = SentryFlutterOptions();
      String? signedIn = 'x1';
      configureSentryOptions(
        o,
        dsn: 'https://k@o1.ingest.de.sentry.io/1',
        release: 'movera-rider@1.4.0+52',
        role: 'rider',
        userId: () async => signedIn,
      );
      expect(o.sendDefaultPii, isFalse);
      expect(o.tracesSampleRate, 0);
      expect(o.enableAutoPerformanceTracing, isFalse);
      expect(o.enableNativeCrashHandling, isTrue);
      expect(o.anrEnabled, isTrue);
      expect(o.enableAppHangTracking, isTrue);
      expect(o.attachScreenshot, isFalse);
      expect(o.attachViewHierarchy, isFalse);
      // iOS NSURLSession breadcrumbs / failed requests carry raw URL queries.
      expect(o.recordHttpBreadcrumbs, isFalse);
      expect(o.captureFailedRequests, isFalse);
      expect(o.autoInitializeNativeSdk, isTrue);
      expect(o.environment, 'test');
      expect(o.beforeSendTransaction, isNotNull);
      expect(o.release, 'movera-rider@1.4.0+52');
      final sent = await o.beforeSend!(
        SentryEvent(
          user: SentryUser(id: 'old', email: 'a@b.se'),
        ),
        Hint(),
      );
      expect(sent!.user!.id, 'x1');
      expect(sent.user!.email, isNull);
      expect(sent.tags, {'role': 'rider'});
      expect(o.beforeSendTransaction, isNotNull);
      signedIn = null; // signed out
      final after = await o.beforeSend!(
        SentryEvent(user: SentryUser(id: 'x1')),
        Hint(),
      );
      expect(after!.user, isNull);
    },
  );

  group('off means no send', () {
    late int inits;
    late int closes;
    late int reads;
    SentryStarter starter(String dsn, bool? Function() answer) => SentryStarter(
      dsn: dsn,
      readSwitch: () async {
        reads++;
        return answer();
      },
      init: () async => inits++,
      close: () async => closes++,
    );
    setUp(() {
      inits = 0;
      closes = 0;
      reads = 0;
    });
    test('no DSN: the switch is not read and Sentry never starts', () async {
      await starter('', () => true).check();
      expect(reads, 0);
      expect(inits, 0);
    });
    test('switch off or no answer: Sentry never starts', () async {
      await starter('https://k@o1.ingest.de.sentry.io/1', () => false).check();
      await starter('https://k@o1.ingest.de.sentry.io/1', () => null).check();
      expect(inits, 0);
    });
    test('a failed init is not "started" and is tried again', () async {
      var fail = true;
      final s = SentryStarter(
        dsn: 'https://k@o1.ingest.de.sentry.io/1',
        readSwitch: () async => true,
        init: () async {
          inits++;
          if (fail) throw StateError('init failed');
        },
        close: () async => closes++,
      );
      await s.check();
      expect(s.started, isFalse);
      fail = false;
      await s.check();
      expect(s.started, isTrue);
      expect(inits, 2);
    });
    test(
      'on: starts once; back to the front with off: closed at once; on again: starts',
      () async {
        bool? answer = true;
        final s = starter('https://k@o1.ingest.de.sentry.io/1', () => answer);
        await s.check();
        await s.check();
        expect(inits, 1);
        answer = false;
        await s.check();
        expect(closes, 1);
        expect(s.started, isFalse);
        answer = true;
        await s.check();
        expect(inits, 2);
      },
    );
  });

  test('tokenSubject: only the internal id of the token', () {
    String part(Map<String, Object?> m) =>
        base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    expect(
      tokenSubject('h.${part({'sub': 'rdr_1', 'email': 'a@b.se'})}.s'),
      'rdr_1',
    );
    expect(tokenSubject('h.${part({'sub': 'a@b.se'})}.s'), isNull);
    expect(tokenSubject(null), isNull);
    expect(tokenSubject('nope'), isNull);
  });

  test('web: the Sentry JS SDK is not loaded', () {
    final o = SentryFlutterOptions();
    configureSentryOptions(
      o,
      dsn: 'd',
      release: 'r',
      role: 'rider',
      isWeb: true,
    );
    expect(o.autoInitializeNativeSdk, isFalse);
  });

  test(
    'S2: contexts, culprit, fingerprint, serverName, mechanism, native HTTP query keys',
    () {
      final event = SentryEvent(
        culprit: 'trip for anna@example.se',
        fingerprint: ['GET /search?q=Anna'],
        serverName: 'Annas-MacBook',
        exceptions: [
          SentryException(
            type: 'StateError',
            value: 'x',
            mechanism: Mechanism(
              type: 'generic',
              description: 'phone +46701234567',
              data: {'riderName': 'Anna'},
            ),
          ),
        ],
        breadcrumbs: [
          Breadcrumb(
            type: 'http',
            data: {
              'url': 'https://api/x?q=Anna',
              'http.query': 'q=Anna',
              'http.fragment': 'f',
            },
          ),
        ],
      );
      event.contexts['trip'] = {'pickupAddress': 'Storgatan 12', 'n': 1};
      event.contexts.device = SentryDevice(
        name: "Anna's iPhone",
        model: 'iPhone15,2',
      );
      event.contexts.operatingSystem = SentryOperatingSystem(
        name: 'iOS',
        version: '18.1',
      );
      final out = scrubSentryEvent(event);
      expect(out.culprit, 'trip for [email]');
      expect(out.fingerprint, ['GET /search']);
      expect(out.serverName, isNull);
      expect(out.exceptions!.single.mechanism!.description, 'phone [phone]');
      expect(out.exceptions!.single.mechanism!.data, {
        'riderName': '[redacted]',
      });
      expect(out.breadcrumbs!.single.data, {
        'url': 'https://api/x',
        'http.query': '[redacted]',
        'http.fragment': '[redacted]',
      });
      expect(out.contexts['trip'], {'pickupAddress': '[redacted]', 'n': 1});
      expect(out.contexts.device!.name, isNull);
      expect(out.contexts.device!.model, 'iPhone15,2');
      expect(out.contexts.operatingSystem!.name, 'iOS');
    },
  );

  test('fail closed beyond depth 8', () {
    Object? deep = 'x';
    for (var i = 0; i < 10; i++) {
      deep = {'k': deep};
    }
    expect(jsonEncode(scrubSentryValue(deep)).contains('"x"'), isFalse);
  });

  test('8 KB cap: [truncated], and hostile text scrubs fast', () {
    // Scrub first, then cut at a space (never inside an e-mail or phone).
    expect(scrubSentryText('a' * 9000), '[truncated]');
    final cut = scrubSentryText('${'w ' * 4094}anna@example.se');
    expect(cut.endsWith('[truncated]') && !cut.contains('anna'), isTrue);
    // L-FLAKY-SENTRY-SCRUB-TIMING: a busy test machine slows every scrub,
    // so the hostile texts are timed against plain words of the same length
    // in the same run (best of five, taken in turns): load slows both. A
    // slow (backtracking) scrub is hundreds of times slower and fails both
    // the ratio and the plain ceiling. Today: about 10x at most (one 8 KB
    // word, 130 ms against 14 ms for plain words).
    int micros(String text) {
      final watch = Stopwatch()..start();
      scrubSentryText(text);
      return watch.elapsedMicroseconds;
    }

    void fast(String hostile) {
      final plain = 'hej ' * (hostile.length ~/ 4);
      var h = 1 << 62, p = 1 << 62;
      for (var i = 0; i < 5; i++) {
        final a = micros(hostile), b = micros(plain);
        if (a < h) h = a;
        if (b < p) p = b;
      }
      final why = '${hostile.substring(0, 4)}…: $h µs, plain $p µs';
      expect(h, lessThan(40 * p + 20000), reason: why);
      expect(h, lessThan(2000000), reason: why);
    }

    fast('${'/' * 65536}?q=Anna');
    for (final s in ['a' * 8192, '0-' * 4096, 'a: ' * 2730, 'aaa.' * 2048]) {
      fast(s);
    }
  });

  test('nested values under non-risky keys and Map.toString', () {
    final trip = {
      'trip': {
        'driver': {'firstName': 'Bo'},
        'stops': [
          {'lat': 59.33, 'lng': 18.06},
        ],
      },
    };
    final text = scrubSentryText(trip.toString());
    expect(text.contains('Bo'), isFalse);
    expect(text.contains('59.33'), isFalse);
    expect(scrubSentryValue(trip), {
      'trip': {
        'driver': {'firstName': '[redacted]'},
        'stops': [
          {'lat': '[redacted]', 'lng': '[redacted]'},
        ],
      },
    });
  });

  test(
    'allowlist through the real SDK hooks: no adversarial text reaches the sent event',
    () async {
      final adversarial = _adversarial;
      final cases = (adversarial['cases'] as List).cast<Map<String, dynamic>>();
      final transport = _CaptureTransport();
      late SentryOptions options;
      await Sentry.init((o) {
        options = o;
        o.dsn = 'https://k@o1.ingest.de.sentry.io/1';
        o.transport = transport;
        o.release = 'movera-rider@1.4.0+52';
        o.attachStacktrace = true;
        applySentryAllowlist(o, role: 'rider', userId: () async => 'usr_1');
      });
      for (final c in cases) {
        final t = c['text'] as String;
        Sentry.addBreadcrumb(
          Breadcrumb(
            category: 'console',
            message: t,
            data: {
              'arguments': [t],
              'text': t,
            },
          ),
        );
        Sentry.addBreadcrumb(
          Breadcrumb(
            category: 'navigation',
            data: {'from': t, 'to': '/riders/$t'},
          ),
        );
        Sentry.addBreadcrumb(
          Breadcrumb(
            category: 'http',
            data: {
              'method': 'GET',
              'url': 'https://api/riders/$t?q=$t',
              'status_code': 500,
            },
          ),
        );
        await Sentry.configureScope((s) async {
          await s.setTag('who', t);
          await s.setContexts('trip', {'text': t});
          await s.setUser(
            SentryUser(id: 'usr_1', email: 'anna@example.se', username: t),
          );
        });
        await Sentry.captureException(
          StateError(t),
          stackTrace: StackTrace.current,
        );
        await Sentry.captureMessage(t);
      }
      await Sentry.close();
      final wire = StringBuffer();
      final checked = <String>[];
      for (final e in transport.envelopes) {
        final bytes = <int>[];
        await for (final chunk in e.envelopeStream(options)) {
          bytes.addAll(chunk);
        }
        wire.write(utf8.decode(bytes));
        checked.add(_withoutSentryIds(utf8.decode(bytes)));
      }
      final text = wire.toString();
      expect(
        transport.envelopes.length,
        greaterThanOrEqualTo(cases.length * 2),
      );
      expect(_leaks(checked.join('\n')), isEmpty, reason: 'leaked');
      expect(text.contains('[message removed]'), isTrue);
      expect(text.contains('"role":"rider"'), isTrue);
    },
  );

  test('the leak check itself: a random Sentry id is no leak; 75002 anywhere '
      'else, or in such a field that is no id, is', () {
    // Made-up ids that hold the fixture's Paris postcode by chance.
    const id32 = 'b26118222e444a2d89275002cccc7c73';
    const id16 = '2d89275002cccc7c';
    String envelope(List<Object?> lines) =>
        [for (final l in lines) jsonEncode(l)].join('\n');
    expect(
      _leaks(
        _withoutSentryIds(
          envelope([
            {
              'event_id': id32,
              'trace': {'trace_id': id32},
            },
            {'type': 'event', 'length': 1},
            {
              'event_id': id32,
              'contexts': {
                'trace': {'trace_id': id32, 'span_id': id16},
              },
            },
          ]),
        ),
      ),
      isEmpty,
    );
    final found = <Object?>[
      {'message': '75002'},
      {
        'extra': {'note': id32},
      },
      {
        'tags': {'who': id16},
      },
      {
        'user': {'id': id32},
      },
      {
        'breadcrumbs': [
          {
            'data': {'from': '75002 Paris'},
          },
        ],
      },
      {'event_id': '75002'},
      {'event_id': '$id32 Paris'},
      {'event_id': id16},
      {'event_id': id32.toUpperCase()},
      {'trace_id': '75002 Paris'},
      {'trace_id': id16},
      {'span_id': '75002'},
      {'span_id': id32},
      {
        'event_id': {'text': '75002'},
      },
      {
        'event_id': ['75002'],
      },
    ];
    for (final event in found) {
      expect(
        _leaks(_withoutSentryIds(envelope([event]))),
        contains('75002'),
        reason: jsonEncode(event),
      );
    }
    // A line that is no JSON is checked as it is, ids and all.
    expect(_leaks(_withoutSentryIds('not json $id32')), contains('75002'));
    for (final n in _needles) {
      for (final field in ['event_id', 'trace_id', 'span_id', 'message']) {
        expect(
          _leaks(
            _withoutSentryIds(
              envelope([
                {field: n},
              ]),
            ),
          ),
          contains(n),
          reason: '$field: $n',
        );
      }
    }
  });

  test('route templates keep only known segments; others are :x', () {
    expect(
      sentryPathTemplate(
        'https://api.movera.se/api/v1/riders/rdr_1/trips?q=Anna',
      ),
      '/api/v1/riders/:x/trips',
    );
    expect(sentryPathTemplate('/places/anna/svensson'), '/places/:x/:x');
  });
}

/// Every needle of the adversarial fixture: none may reach Sentry.
final List<String> _needles = [
  for (final c in (_adversarial['cases'] as List).cast<Map<String, dynamic>>())
    ...(c['needles'] as List).cast<String>(),
];

/// The needles found in [wire], as they are or JSON-escaped.
List<String> _leaks(String wire) => [
  for (final n in _needles)
    if (wire.contains(n) ||
        wire.contains(jsonEncode(n).substring(1, jsonEncode(n).length - 1)))
      n,
];

/// The random ids Sentry makes itself, by field and exact form. Such an id can
/// hold "75002" (a Paris postcode of the fixture) by chance: about 1 run in
/// 200 sends 204 of them (L-SENTRY-TEST-RANDOM, 2026-12-22; the admin's
/// c7b330f does the same).
final Map<String, RegExp> _sentryIds = {
  'event_id': RegExp(r'^[0-9a-f]{32}$'),
  'trace_id': RegExp(r'^[0-9a-f]{32}$'),
  'span_id': RegExp(r'^[0-9a-f]{16}$'),
};

/// One sent envelope without those ids: in every JSON line, a value of such a
/// field that is exactly such an id becomes "[sentry id]". Everything else
/// stays, and a line that is no JSON stays as it is.
String _withoutSentryIds(String envelope) => [
  for (final line in envelope.split('\n'))
    () {
      final Object? json;
      try {
        json = jsonDecode(line);
      } on FormatException {
        return line;
      }
      return jsonEncode(_dropSentryIds(json));
    }(),
].join('\n');

Object? _dropSentryIds(Object? value) => switch (value) {
  Map() => {
    for (final e in value.entries)
      e.key:
          e.value is String &&
              (_sentryIds[e.key]?.hasMatch(e.value as String) ?? false)
          ? '[sentry id]'
          : _dropSentryIds(e.value),
  },
  List() => [for (final v in value) _dropSentryIds(v)],
  _ => value,
};

class _CaptureTransport implements Transport {
  final envelopes = <SentryEnvelope>[];

  @override
  Future<SentryId?> send(SentryEnvelope envelope) async {
    envelopes.add(envelope);
    return SentryId.newId();
  }
}
