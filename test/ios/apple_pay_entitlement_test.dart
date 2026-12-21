import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Parses the top-level `<dict>` of an Apple plist into a Dart map.
/// Supports the value types used in entitlements: string, true/false, array
/// of strings. Fails on anything it does not understand, so a malformed
/// entitlements file breaks the test instead of passing silently.
Map<String, Object> parsePlistDict(String xml) {
  final body = RegExp(
    r'<plist[^>]*>\s*<dict>([\s\S]*)</dict>\s*</plist>',
  ).firstMatch(xml);
  if (body == null) throw const FormatException('no top-level plist dict');
  final token = RegExp(
    r'<key>([^<]*)</key>\s*(?:<string>([^<]*)</string>|<(true|false)\s*/>|<array>([\s\S]*?)</array>|<array\s*/>)',
  );
  final result = <String, Object>{};
  var rest = body.group(1)!.trim();
  while (rest.isNotEmpty) {
    final m = token.matchAsPrefix(rest);
    if (m == null) throw FormatException('unparsed plist entry: $rest');
    final key = m.group(1)!;
    if (result.containsKey(key)) throw FormatException('duplicate key $key');
    if (m.group(2) != null) {
      result[key] = m.group(2)!;
    } else if (m.group(3) != null) {
      result[key] = m.group(3) == 'true';
    } else {
      final items = (m.group(4) ?? '').trim();
      final strings = <String>[];
      var r = items;
      final item = RegExp(r'<string>([^<]*)</string>\s*');
      while (r.isNotEmpty) {
        final s = item.matchAsPrefix(r);
        if (s == null) throw FormatException('unparsed array item: $r');
        strings.add(s.group(1)!);
        r = r.substring(s.end);
      }
      result[key] = strings;
    }
    rest = rest.substring(m.end).trim();
  }
  return result;
}

void main() {
  test('Runner.entitlements carries the Apple Pay merchant id', () {
    final plist = parsePlistDict(
      utf8.decode(File('ios/Runner/Runner.entitlements').readAsBytesSync()),
    );
    expect(
      plist['com.apple.developer.in-app-payments'],
      contains('merchant.com.movera.rider'),
    );
    expect(plist['aps-environment'], isA<String>());
    expect(plist['com.apple.developer.applesignin'], isA<List<String>>());
  });

  test('plist parser rejects an unknown entry instead of passing', () {
    expect(
      () => parsePlistDict(
        '<plist><dict><key>a</key><integer>1</integer></dict></plist>',
      ),
      throwsFormatException,
    );
  });
}
