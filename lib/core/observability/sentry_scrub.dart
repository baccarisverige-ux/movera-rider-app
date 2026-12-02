import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry.scrub`, `fixtures/sentry_scrub.json`;
/// owner 2026-12-02): Sentry never receives a name, phone, e-mail, address,
/// coordinates or search text. The same rule set as the server and the admin
/// panel (sentryScrub.ts / sentryRules.ts):
/// 0. a string over 8192 characters is cut and ends with [truncated];
/// 1. risky keys, matched on whole words of the key (camelCase, snake_case,
///    dots and dashes split; not latency, Platform, LateInitializationError)
///    -> the whole value [redacted] (maps, "key" / 'key' / key text); the
///    value of a non-risky key is scanned on (nested objects, arrays,
///    Map.toString);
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
  'namn',
  'nom',
  'prénom',
  'prenom',
  'address',
  'adress',
  'street',
  'pickup',
  'dropoff',
  'destination',
  'from',
  'to',
  'email',
  'mail',
  'phone',
  'telefon',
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
  'rider',
  'passenger',
};
const _maxDepth = 8;

/// A string longer than this is cut and ends with [truncated].
const sentryMaxText = 8192;

/// True when one word of the key is risky.
bool sentryRiskyKey(String key) {
  final words = key
      .replaceAllMapped(
        RegExp(r'([\p{Ll}\p{N}])(\p{Lu})', unicode: true),
        (m) => '${m[1]} ${m[2]}',
      )
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true));
  return words.any(_riskyWords.contains) ||
      _riskyWords.contains(
        key.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), ''),
      );
}

final _keyAt = RegExp(
  r'''(["']?)([\p{L}_][\p{L}\p{N}_.-]{0,40})\1(\s*[:=]\s*)''',
  unicode: true,
);

/// The end of the value that starts at [i]: a quoted string, a balanced
/// object / array, or up to , ; & } ] or a new line.
int _valueEnd(String text, int i) {
  if (i >= text.length) return i;
  final c = text[i];
  if (c == '"' || c == "'") {
    for (var j = i + 1; j < text.length; j++) {
      if (text[j] == r'\') {
        j++;
      } else if (text[j] == c) {
        return j + 1;
      }
    }
    return text.length;
  }
  if (c == '{' || c == '[') {
    var depth = 0;
    for (var j = i; j < text.length; j++) {
      final d = text[j];
      if (d == '{' || d == '[') {
        depth++;
      } else if ((d == '}' || d == ']') && --depth == 0) {
        return j + 1;
      }
    }
    return text.length;
  }
  var j = i;
  while (j < text.length && !',;&}]\n'.contains(text[j])) {
    j++;
  }
  return j;
}

/// Risky key: value -> [redacted] (a quoted value keeps its quote); other
/// keys: scanning goes on inside the value (nested objects and arrays).
String _scrubPairs(String text) {
  final out = StringBuffer();
  var last = 0;
  var from = 0;
  while (from <= text.length) {
    Match? m;
    for (final x in _keyAt.allMatches(text, from)) {
      m = x;
      break;
    }
    if (m == null) break;
    from = m.end;
    if (!sentryRiskyKey(m[2]!)) continue;
    final start = m.end;
    if (text.startsWith('[redacted]', start) ||
        text.startsWith('"[redacted]"', start)) {
      continue;
    }
    final end = _valueEnd(text, start);
    final q = start < text.length && (text[start] == '"' || text[start] == "'")
        ? text[start]
        : '';
    out
      ..write(text.substring(last, start))
      ..write('$q[redacted]$q');
    last = end;
    from = end;
  }
  out.write(text.substring(last));
  return out.toString();
}

final _wordGeo = RegExp(
  r'\b(lat|latitude|lng|lon|long|longitude)(\s+)-?\d{1,3}[.,]\d+',
  caseSensitive: false,
  unicode: true,
);
final _email = RegExp(
  r'[\p{L}\p{N}._%+-]{1,64}(?:@|%2540|%40|\s?[(\[]at[)\]]\s?)[\p{L}\p{N}.-]+\.[A-Za-z]{2,}',
  caseSensitive: false,
  unicode: true,
);

/// Linear: a whitespace / quote separated token with a / loses everything
/// from its ?.
final _token = RegExp(r'''[^\s"']+''');
String _dropQuery(String s) => s.replaceAllMapped(_token, (m) {
  final tok = m[0]!;
  final q = tok.indexOf('?');
  return q >= 0 && tok.contains('/') ? tok.substring(0, q) : tok;
});

/// Cut at a whitespace before [max] (never inside a word, an e-mail or a
/// phone); no whitespace = all of it goes.
String sentryCutAtSpace(String s, int max) {
  if (s.length <= max) return s;
  final a = s.lastIndexOf(' ', max);
  final b = s.lastIndexOf('\n', max);
  final at = a > b ? a : b;
  return '${at > 0 ? s.substring(0, at) : ''}[truncated]';
}

final _dms = RegExp(
  r'''\d{1,3}°\s?\d{1,2}['′]\s?\d{1,2}(?:[.,]\d+)?["″]?\s?[NSEWÖV]?''',
  unicode: true,
);
final _ne = RegExp(
  r'(?:\b[NS]\s?\d{1,3}(?:[.,]\d+)?°?[,\s]+[EWÖV]\s?\d{1,3}(?:[.,]\d+)?°?|\b\d{1,3}(?:[.,]\d+)?°?\s?[NS][,\s]+\d{1,3}(?:[.,]\d+)?°?\s?[EWÖV])\b',
  unicode: true,
);
final _geoArray = RegExp(
  r'\[\s*-?\d{1,2}\.\d{2,}\s*,\s*-?\d{1,3}\.\d{2,}\s*\]',
);
final _geo = RegExp(
  r'-?\d{1,3}\.\d{2,}\s*[,;]\s*-?\d{1,3}\.\d{2,}|-?\d{1,3},\d{3,}\s+-?\d{1,3},\d{3,}|-?\d{1,3}\.\d{3,}\s+-?\d{1,3}\.\d{3,}',
);
final _street = RegExp(
  r'[\p{L}-]{0,30}(?:gatan|gata|vägen|väg|gränd|torget|torg|strand|kajen|plan|allén|stigen|backen|street|road|avenue|lane|drive)\s+\d+[A-Za-z]?\b',
  caseSensitive: false,
  unicode: true,
);
final _enStreet = RegExp(
  r'\b\d+[A-Za-z]?\s+(?:[A-Z][a-z]+\s+){1,3}(?:Street|St|Road|Rd|Avenue|Ave|Lane|Drive|Way|Place)\b',
);
final _frStreet = RegExp(
  r'\b\d+(?:\s?(?:bis|ter))?,?\s+(?:rue|avenue|boulevard|bd|allée|place|chemin|impasse|quai)\s+[^,;\n]+',
  caseSensitive: false,
  unicode: true,
);
final _nr = RegExp(r'\bnr\.?\s?\d+[A-Za-z]?\b', caseSensitive: false);
final _postcode = RegExp(
  r'\b(?:\d{3}\s\d{2}|\d{5})\s+\p{Lu}\p{Ll}+(?:-\p{Lu}\p{Ll}+)?',
  unicode: true,
);
final _phone = RegExp(
  r'(?:\+\d{1,3}\s?(?:\(\d{1,4}\)\s?)?(?:[\s.-]?\d){6,12}|\(0\d{1,3}\)\s?(?:[\s.-]?\d){5,8}|\b(?:46|33)\d{8,10}|\b0\d(?:[\s.-]?\d){6,12})\b',
);

/// Cut at [sentryMaxText], then: risky key values, e-mails, URL queries,
/// coordinates, addresses and phones (contract.json#sentry.scrub).
String scrubSentryText(String input) => sentryCutAtSpace(
  _scrubInner(_dropQuery(sentryCutAtSpace(input, 65536))),
  sentryMaxText,
);

String _scrubInner(String text) {
  return _scrubPairs(text)
      .replaceAllMapped(_wordGeo, (m) => '${m[1]}${m[2]}[redacted]')
      .replaceAll(_email, '[email]')
      .replaceAll(_dms, '[geo]')
      .replaceAll(_ne, '[geo]')
      .replaceAll(_geoArray, '[geo]')
      .replaceAll(_geo, '[geo]')
      .replaceAll(_street, '[address]')
      .replaceAll(_enStreet, '[address]')
      .replaceAll(_frStreet, '[address]')
      .replaceAll(_nr, '[address]')
      .replaceAll(_postcode, '[address]')
      .replaceAll(_phone, '[phone]');
}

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

/// Second-layer helper, NOT used by beforeSend since round 5 (the allowlist in
/// sentry_allow.dart rebuilds the event); kept for the scrub tests (Rule 21).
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
