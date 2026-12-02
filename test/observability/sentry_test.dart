import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/sentry_scrub.dart';
import 'package:movera_rider/core/observability/sentry_start.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry`; owner 2026-12-02 "Yes, add
/// Sentry", never a name, phone, e-mail or address). Rule 36: fails on main
/// — there is no sentry_scrub.dart or sentry_start.dart.
void main() {
  final fixture =
      jsonDecode(File('contracts/fixtures/sentry_scrub.json').readAsStringSync())
          as Map<String, dynamic>;

  group('scrub (fixtures/sentry_scrub.json)', () {
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test(c['in'] as String, () {
        expect(scrubSentryText(c['in'] as String), c['out']);
      });
    }
  });

  test('scrubSentryEvent: user is { id } only; message, exception, crumbs, extra, tags scrubbed; request dropped', () {
    final event = SentryEvent(
      message: SentryMessage('mail anna@example.se'),
      user: SentryUser(id: 'rdr_8f2a91c4', email: 'a@b.se', username: 'Anna', ipAddress: '1.2.3.4'),
      exceptions: [SentryException(type: 'StateError', value: 'phone +46701234567')],
      breadcrumbs: [Breadcrumb(message: 'name: Anna', data: {'email': 'a@b.se', 'n': 3})],
      // ignore: deprecated_member_use
      extra: {'first_name': 'Anna', 'note': '+33612345678'},
      tags: {'where': 'pos 59.33258,18.06490'},
      request: SentryRequest(url: 'https://x', cookies: 'c'),
    );
    final out = scrubSentryEvent(event);
    expect(out.user?.id, 'rdr_8f2a91c4');
    expect(out.user?.email, isNull);
    expect(out.user?.username, isNull);
    expect(out.user?.ipAddress, isNull);
    expect(out.message?.formatted, 'mail [email]');
    expect(out.exceptions!.single.value, 'phone [phone]');
    expect(out.breadcrumbs!.single.message, 'name: [name]');
    expect(out.breadcrumbs!.single.data, {'email': '[email]', 'n': 3});
    // ignore: deprecated_member_use
    expect(out.extra, {'first_name': '[name]', 'note': '[phone]'});
    expect(out.tags, {'where': 'pos [geo]'});
    expect(out.request, isNull);
  });

  test('the options: no default PII, traces 0.1, native crashes and hangs on, scrubber, role tag', () async {
    final o = SentryFlutterOptions();
    configureSentryOptions(o, dsn: 'https://k@o1.ingest.de.sentry.io/1', release: 'movera-rider@1.4.0+52', role: 'rider');
    expect(o.sendDefaultPii, isFalse);
    expect(o.tracesSampleRate, 0.1);
    expect(o.enableNativeCrashHandling, isTrue);
    expect(o.anrEnabled, isTrue);
    expect(o.enableAppHangTracking, isTrue);
    expect(o.attachScreenshot, isFalse);
    expect(o.release, 'movera-rider@1.4.0+52');
    final sent = await o.beforeSend!(SentryEvent(user: SentryUser(id: 'x1', email: 'a@b.se')), Hint());
    expect(sent!.user!.email, isNull);
    expect(sent.tags!['role'], 'rider');
  });

  group('off means no send', () {
    late int inits;
    late int closes;
    late int reads;
    bool? cached;
    SentryStarter starter(String dsn, bool? answer) => SentryStarter(
          dsn: dsn,
          readSwitch: () async {
            reads++;
            return answer;
          },
          readCached: () async => cached,
          writeCached: (on) async => cached = on,
          init: () async => inits++,
          close: () async => closes++,
        );
    setUp(() {
      inits = 0;
      closes = 0;
      reads = 0;
      cached = null;
    });
    test('no DSN: the switch is not read and Sentry never starts', () async {
      await starter('', true).start();
      expect(reads, 0);
      expect(inits, 0);
    });
    test('switch off or no answer: Sentry never starts', () async {
      await starter('https://k@o1.ingest.de.sentry.io/1', false).start();
      await starter('https://k@o1.ingest.de.sentry.io/1', null).start();
      expect(inits, 0);
    });
    test('switch on: starts once, the answer is kept for the next start', () async {
      final s = starter('https://k@o1.ingest.de.sentry.io/1', true);
      await s.start();
      expect(inits, 1);
      expect(cached, isTrue);
    });
    test('kept on but the server now says off: Sentry is closed', () async {
      cached = true;
      final s = starter('https://k@o1.ingest.de.sentry.io/1', false);
      await s.start();
      expect(closes, 1);
      expect(s.started, isFalse);
      expect(cached, isFalse);
    });
  });

  test('tokenSubject: only the internal id of the token', () {
    String part(Map<String, Object?> m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    expect(tokenSubject('h.${part({'sub': 'rdr_1', 'email': 'a@b.se'})}.s'), 'rdr_1');
    expect(tokenSubject('h.${part({'sub': 'a@b.se'})}.s'), isNull);
    expect(tokenSubject(null), isNull);
    expect(tokenSubject('nope'), isNull);
  });
}
