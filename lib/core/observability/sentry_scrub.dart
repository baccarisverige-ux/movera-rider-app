import 'package:sentry_flutter/sentry_flutter.dart';

/// Contract v0.18.196 (`contract.json#sentry.neverSent`,
/// `fixtures/sentry_scrub.json`; owner 2026-12-02 "Yes, add Sentry"):
/// Sentry never receives a name, phone, e-mail, address or coordinates.
/// The same rules as the admin panel's scrubber: e-mails -> [email],
/// coordinates -> [geo], the value after a name key -> [name], 8-15 digit
/// phone numbers -> [phone]. The user becomes `{ id }` only and the request
/// (headers, cookies, body) is dropped.
const sentryNameKeys = <String>{
  'name',
  'firstname',
  'first_name',
  'lastname',
  'last_name',
  'fullname',
  'full_name',
  'displayname',
};

final _email = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
final _geo = RegExp(r'-?\d{1,3}\.\d{4,}\s?,\s?-?\d{1,3}\.\d{4,}');
final _named = RegExp(
  r'\b(name|firstName|first_name|lastName|last_name|fullName|full_name|displayName)(\s*[:=]\s*)("?)([^,;&\n"]+)\3',
  caseSensitive: false,
);
final _phone = RegExp(r'\+?\d[\d\s().-]{6,}\d');

String scrubSentryText(String text) {
  var out = text.replaceAll(_email, '[email]').replaceAll(_geo, '[geo]');
  out = out.replaceAllMapped(
    _named,
    (m) => '${m[1]}${m[2]}${m[3]}[name]${m[3]}',
  );
  return out.replaceAllMapped(_phone, (m) {
    final digits = m[0]!.replaceAll(RegExp(r'\D'), '').length;
    return digits >= 8 && digits <= 15 ? '[phone]' : m[0]!;
  });
}

Object? _deep(Object? value, String? key, int depth) {
  if (value is String) {
    return key != null && sentryNameKeys.contains(key.toLowerCase())
        ? '[name]'
        : scrubSentryText(value);
  }
  if (depth > 6) return value;
  if (value is List) return [for (final v in value) _deep(v, null, depth + 1)];
  if (value is Map) {
    return {
      for (final e in value.entries)
        e.key: _deep(e.value, e.key is String ? e.key as String : null, depth + 1),
    };
  }
  return value;
}

Map<String, dynamic>? scrubSentryMap(Map<String, dynamic>? map) =>
    map == null ? null : Map<String, dynamic>.from(_deep(map, null, 0)! as Map);

Breadcrumb? scrubSentryBreadcrumb(Breadcrumb? crumb) {
  if (crumb == null) return null;
  final message = crumb.message;
  if (message != null) crumb.message = scrubSentryText(message);
  crumb.data = scrubSentryMap(crumb.data);
  return crumb;
}

/// The `beforeSend` hook: the event is kept, only personal data goes.
SentryEvent scrubSentryEvent(SentryEvent event) {
  final message = event.message;
  if (message != null) {
    event.message = SentryMessage(
      scrubSentryText(message.formatted),
      template: message.template == null ? null : scrubSentryText(message.template!),
    );
  }
  final user = event.user;
  if (user != null) event.user = SentryUser(id: user.id);
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final value = e.value;
    if (value != null) e.value = scrubSentryText(value);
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
        e.key: sentryNameKeys.contains(e.key.toLowerCase())
            ? '[name]'
            : scrubSentryText(e.value),
    };
  }
  event.request = null;
  return event;
}
