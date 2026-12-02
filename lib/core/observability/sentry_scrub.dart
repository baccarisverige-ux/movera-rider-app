import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry.neverSent`, `.scrub`,
/// `fixtures/sentry_scrub.json`; owner 2026-12-02): Sentry never receives a
/// name, phone, e-mail, address, coordinates or search text. The same rule
/// set as the server and the admin panel:
/// 1. a value under a risky key (name, address, street, pickup, dropoff,
///    destination, email, phone, lat, lng, lon, coord; quoted JSON keys and
///    key: / key= text too) -> [redacted], whatever it holds;
/// 2. e-mails (also %40-encoded) -> [email]; 3. URL / path queries dropped;
/// 4. coordinate pairs -> [geo]; 5. street + number, postcode + town ->
///    [address]; 6. + country code or 06 / 07 mobiles -> [phone] (never
///    epoch ms, ids or IPv4). JSON parse errors lose their whole message.
final sentryRiskyKey = RegExp(
  r'(name|address|street|pickup|dropoff|destination|email|phone|lat|lng|lon|coord)',
  caseSensitive: false,
);
const _key =
    r'[A-Za-z_]*(?:name|address|street|pickup|dropoff|destination|email|phone|lat|lng|lon|coord)[A-Za-z_]*';
final _quoted = RegExp(
  '"($_key)"(\\s*:\\s*)("(?:[^"\\\\]|\\\\.)*"|[^,}\\]\\n]+)',
  caseSensitive: false,
);
final _bare = RegExp(
  '\\b($_key)(\\s*[:=]\\s*)(?!"?\\[redacted\\])([^,;&}\\]\\n]+)',
  caseSensitive: false,
);
final _email = RegExp(
  r'[A-Za-z0-9._%+-]+(?:@|%40)[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  caseSensitive: false,
);
final _query = RegExp(r'''((?:https?://[^\s/?#]+)?/[^\s?#"']*)\?[^\s#"']*''');
final _geo = RegExp(r'-?\d{1,3}\.\d{3,}\s?,\s?-?\d{1,3}\.\d{3,}');
final _street = RegExp(
  r'\b[A-Za-zÅÄÖåäöÉéÈèÜü-]+(?:gatan|vägen|gränd|torget|plan|allén|stigen|backen|street|road|avenue)\s+\d+[A-Za-z]?\b',
  caseSensitive: false,
);
final _frStreet = RegExp(
  r'\b\d+(?:\s?(?:bis|ter))?,?\s+(?:rue|avenue|boulevard|bd|allée|place|chemin|impasse|quai)\s+[^,;\n]+',
  caseSensitive: false,
);
final _postcode = RegExp(
  r'\b(?:\d{3}\s\d{2}|\d{5})\s+[A-ZÅÄÖÉ][A-Za-zÅÄÖåäöÉéèü-]+',
);
final _phone = RegExp(
  r'(?:\+\d{1,3}(?:[\s.-]?\d){6,12}|\b0[67](?:[\s.-]?\d){8})\b',
);

String scrubSentryText(String text) => text
    .replaceAllMapped(_quoted, (m) => '"${m[1]}"${m[2]}"[redacted]"')
    .replaceAllMapped(_bare, (m) => '${m[1]}${m[2]}[redacted]')
    .replaceAll(_email, '[email]')
    .replaceAllMapped(_query, (m) => m[1]!)
    .replaceAll(_geo, '[geo]')
    .replaceAll(_street, '[address]')
    .replaceAll(_frStreet, '[address]')
    .replaceAll(_postcode, '[address]')
    .replaceAll(_phone, '[phone]');

/// Deep: a risky key's value -> [redacted]; every other string scrubbed.
Object? scrubSentryValue(Object? value, [String? key, int depth = 0]) {
  if (key != null && sentryRiskyKey.hasMatch(key)) return '[redacted]';
  if (value is String) return scrubSentryText(value);
  if (depth > 8) return value;
  if (value is List) {
    return [for (final v in value) scrubSentryValue(v, null, depth + 1)];
  }
  if (value is Map) {
    return {
      for (final e in value.entries)
        e.key: scrubSentryValue(
          e.value,
          e.key is String ? e.key as String : null,
          depth + 1,
        ),
    };
  }
  return value;
}

Map<String, dynamic>? scrubSentryMap(Map<String, dynamic>? map) => map == null
    ? null
    : Map<String, dynamic>.from(scrubSentryValue(map)! as Map);

/// JSON parse errors quote their input: the whole value goes.
String scrubSentryException(String? type, String value) {
  final head = value.length > 40 ? value.substring(0, 40) : value;
  return RegExp(
        'FormatException|SyntaxError|JSON',
        caseSensitive: false,
      ).hasMatch('${type ?? ''} $head')
      ? '[redacted]'
      : scrubSentryText(value);
}

Breadcrumb? scrubSentryBreadcrumb(Breadcrumb? crumb) {
  if (crumb == null) return null;
  final message = crumb.message;
  if (message != null) crumb.message = scrubSentryText(message);
  crumb.data = scrubSentryMap(crumb.data);
  return crumb;
}

/// beforeSend and beforeSendTransaction: the event is kept, only personal
/// data goes; the user keeps its id only and the request is dropped.
T scrubSentryEvent<T extends SentryEvent>(T event) {
  final message = event.message;
  if (message != null) {
    event.message = SentryMessage(
      scrubSentryText(message.formatted),
      template: message.template == null
          ? null
          : scrubSentryText(message.template!),
    );
  }
  final transaction = event.transaction;
  if (transaction != null) event.transaction = scrubSentryText(transaction);
  final user = event.user;
  if (user != null) event.user = SentryUser(id: user.id);
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null) e.value = scrubSentryException(e.type, value);
  }
  for (final crumb in event.breadcrumbs ?? const <Breadcrumb>[]) {
    scrubSentryBreadcrumb(crumb);
  }
  // Additional data is deprecated but may still hold text: scrubbed too.
  // ignore: deprecated_member_use
  event.extra = scrubSentryMap(event.extra);
  final tags = event.tags;
  if (tags != null) {
    event.tags = {
      for (final e in tags.entries)
        e.key: sentryRiskyKey.hasMatch(e.key)
            ? '[redacted]'
            : scrubSentryText(e.value),
    };
  }
  event.request = null;
  if (event is SentryTransaction) {
    for (final span in event.spans) {
      final d = span.context.description;
      if (d != null) span.context.description = scrubSentryText(d);
    }
  }
  return event;
}
