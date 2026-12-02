import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry.scrub`, `fixtures/sentry_scrub.json`;
/// owner 2026-12-02): Sentry never receives a name, phone, e-mail, address,
/// coordinates or search text. The same rule set as the server and the admin
/// panel (sentryScrub.ts / sentryRules.ts):
/// 1. risky keys, matched on whole words of the key (camelCase, snake_case,
///    dots and dashes split; not latency, Platform, LateInitializationError)
///    -> the whole value [redacted] (maps, quoted JSON, key: / key= text);
/// 2. e-mails (@, %40, %2540, (at)) -> [email]; 3. URL / path queries dropped;
/// 4. coordinates (pairs, [lat,lng] arrays, "lat 59.3") -> [geo] / [redacted];
/// 5. street + number and postcode + town -> [address];
/// 6. phones (+cc, +46 (0)70, 00cc, 0-numbers of 8-13 digits) -> [phone];
///    never epoch ms, ids, IPv4, ports or durations;
/// 7. JSON parse errors lose their whole message; deeper than 8 -> [redacted].
/// Limit: a free-text name without a key cannot be found by a pattern; the
/// app never puts a person's name in an error message.
const _riskyWords = <String>{
  'name',
  'firstname',
  'lastname',
  'surname',
  'fullname',
  'displayname',
  'username',
  'address',
  'street',
  'pickup',
  'dropoff',
  'destination',
  'email',
  'mail',
  'phone',
  'mobile',
  'tel',
  'msisdn',
  'number',
  'lat',
  'lng',
  'lon',
  'latitude',
  'longitude',
  'coord',
  'coords',
  'coordinates',
  'x',
  'y',
  'query',
  'fragment',
  'search',
  'q',
};
const _maxDepth = 8;

/// True when one word of the key is risky.
bool sentryRiskyKey(String key) {
  final words = key
      .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .toLowerCase()
      .split(RegExp('[^a-z0-9]+'));
  return words.any(_riskyWords.contains) ||
      _riskyWords.contains(key.toLowerCase().replaceAll(RegExp('[^a-z]'), ''));
}

final _quoted = RegExp(
  r'"([A-Za-z_][A-Za-z0-9_.-]{0,40})"(\s*:\s*)("(?:[^"\\]|\\.)*"|\[[^\]]*\]|[^,}\]\n]+)',
);
final _bare = RegExp(
  r'\b([A-Za-z_][A-Za-z0-9_.-]{0,40})(\s*[:=]\s*)(?!"?\[redacted\])(\[[^\]]*\]|[^,;&}\]\n]+)',
);
final _wordGeo = RegExp(
  r'\b(lat|latitude|lng|lon|long|longitude)(\s+)-?\d{1,3}\.\d+',
  caseSensitive: false,
);
final _email = RegExp(
  r'[A-Za-z0-9._%+-]+(?:@|%2540|%40|\s?\(at\)\s?)[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  caseSensitive: false,
);
final _query = RegExp(r'''((?:https?://[^\s/?#]+)?/[^\s?#"']*)\?[^\s#"']*''');
final _geo = RegExp(r'-?\d{1,3}\.\d{3,}(?:\s*,\s*|\s+)-?\d{1,3}\.\d{3,}');
final _geoArray = RegExp(
  r'\[\s*-?\d{1,2}\.\d{2,}\s*,\s*-?\d{1,3}\.\d{2,}\s*\]',
);
final _street = RegExp(
  r'[A-Za-zÅÄÖåäöÉéÈèÜü-]*(?:gatan|gata|vägen|väg|gränd|torget|torg|strand|plan|allén|stigen|backen|street|road|avenue|lane|drive)\s+\d+[A-Za-z]?\b',
  caseSensitive: false,
);
final _frStreet = RegExp(
  r'\b\d+(?:\s?(?:bis|ter))?,?\s+(?:rue|avenue|boulevard|bd|allée|place|chemin|impasse|quai)\s+[^,;\n]+',
  caseSensitive: false,
);
final _postcode = RegExp(
  r'\b(?:\d{3}\s\d{2}|\d{5})\s+[A-ZÅÄÖÉ][a-zåäöéèü]+(?:-[A-Z][a-zåäöéèü]+)?\b',
);
final _phone = RegExp(
  r'(?:\+\d{1,3}\s?(?:\(0\)\s?)?(?:[\s.-]?\d){6,12}|\b0\d(?:[\s.-]?\d){7,12})\b',
);

String scrubSentryText(String text) => text
    .replaceAllMapped(
      _quoted,
      (m) => sentryRiskyKey(m[1]!) ? '"${m[1]}"${m[2]}"[redacted]"' : m[0]!,
    )
    .replaceAllMapped(
      _bare,
      (m) => sentryRiskyKey(m[1]!) ? '${m[1]}${m[2]}[redacted]' : m[0]!,
    )
    .replaceAllMapped(_wordGeo, (m) => '${m[1]}${m[2]}[redacted]')
    .replaceAll(_email, '[email]')
    .replaceAllMapped(_query, (m) => m[1]!)
    .replaceAll(_geoArray, '[geo]')
    .replaceAll(_geo, '[geo]')
    .replaceAll(_street, '[address]')
    .replaceAll(_frStreet, '[address]')
    .replaceAll(_postcode, '[address]')
    .replaceAll(_phone, '[phone]');

/// Deep: a risky key's value -> [redacted]; strings scrubbed; deeper than 8
/// levels -> [redacted] (fail closed).
Object? scrubSentryValue(Object? value, [String? key, int depth = 0]) {
  if (key != null && sentryRiskyKey(key)) return '[redacted]';
  if (value is String) return scrubSentryText(value);
  if (value is! List && value is! Map) return value;
  if (depth >= _maxDepth) return '[redacted]';
  if (value is List) {
    return [for (final v in value) scrubSentryValue(v, null, depth + 1)];
  }
  return {
    for (final e in (value as Map).entries)
      e.key: scrubSentryValue(
        e.value,
        e.key is String ? e.key as String : null,
        depth + 1,
      ),
  };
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

/// Breadcrumbs: message and data scrubbed (keys with query / fragment are
/// risky words, so native HTTP query values are redacted too).
Breadcrumb? scrubSentryBreadcrumb(Breadcrumb? crumb) {
  if (crumb == null) return null;
  final message = crumb.message;
  if (message != null) crumb.message = scrubSentryText(message);
  crumb.data = scrubSentryMap(crumb.data);
  return crumb;
}

/// The typed contexts keep their names and versions (OS, app, runtime); the
/// device name (set by the owner of the phone) goes; every other context is
/// scrubbed like a map.
void _scrubContexts(Contexts contexts) {
  final device = contexts.device;
  if (device != null) device.name = null;
  const typed = {
    'device',
    'os',
    'app',
    'browser',
    'runtime',
    'culture',
    'gpu',
    'trace',
    'response',
    'feedback',
    'flutter_context',
    'theme',
  };
  for (final key in contexts.keys.toList()) {
    if (typed.contains(key)) continue;
    contexts[key] = scrubSentryValue(contexts[key], key, 1);
  }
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
  final culprit = event.culprit;
  if (culprit != null) event.culprit = scrubSentryText(culprit);
  final fingerprint = event.fingerprint;
  if (fingerprint != null) {
    event.fingerprint = [for (final f in fingerprint) scrubSentryText(f)];
  }
  event.serverName = null;
  final user = event.user;
  if (user != null) event.user = SentryUser(id: user.id);
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null) e.value = scrubSentryException(e.type, value);
    final mechanism = e.mechanism;
    if (mechanism != null) {
      final d = mechanism.description;
      if (d != null) mechanism.description = scrubSentryText(d);
      mechanism.data = scrubSentryMap(
        Map<String, dynamic>.from(mechanism.data),
      );
    }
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
        e.key: sentryRiskyKey(e.key) ? '[redacted]' : scrubSentryText(e.value),
    };
  }
  _scrubContexts(event.contexts);
  event.request = null;
  if (event is SentryTransaction) {
    for (final span in event.spans) {
      final d = span.context.description;
      if (d != null) span.context.description = scrubSentryText(d);
    }
  }
  return event;
}
