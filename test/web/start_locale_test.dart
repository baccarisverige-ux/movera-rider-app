import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L-RIDER-LOCALE-START: a browser language Flutter's engine cannot read
/// (`en-US@posix`, `C`, `sv_SE`) ended the start with "Incorrect locale
/// information provided": no app, and an empty page once the loading screen
/// went. web/index.html now hands the engine only codes it can read.
void main() {
  Future<Map<String, dynamic>> run(
    List<String>? languages, {
    List<String>? then,
  }) async {
    final result = await Process.run('node', [
      'test/web/start_locale_harness.js',
      'web/index.html',
      jsonEncode(languages),
      if (then != null) jsonEncode(then),
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return jsonDecode(result.stdout as String) as Map<String, dynamic>;
  }

  for (final (languages, want) in const [
    (['en-US@posix'], ['en-US']),
    (['C'], <String>[]),
    (['sv_SE'], ['sv-SE']),
    (['sv_SE.UTF-8'], ['sv-SE']),
    ([''], <String>[]),
    // The good ones stay, in their order.
    (['sv-SE', 'fr_FR', 'C', 'en'], ['sv-SE', 'fr-FR', 'en']),
  ]) {
    test('$languages: the engine can read every language', () async {
      final out = await run(languages);
      expect(out['unreadable'], isNull);
      expect(out['read'], want);
      expect(out['beforeEngine'], isTrue);
    });
  }

  for (final languages in const <List<String>?>[
    ['sv-SE', 'sv', 'en-US', 'en'],
    ['fr-TN'],
    ['ar-TN', 'fr'],
    ['zh-Hant-TW'],
    [],
    null,
  ]) {
    test('$languages: a good browser is left as it is', () async {
      final out = await run(languages);
      expect(out['read'], languages);
      expect(out['untouched'], isTrue);
    });
  }

  test('a language changed while the page is open is checked too', () async {
    final bad = await run(['sv-SE'], then: ['sv_SE', 'en']);
    expect(bad['unreadable'], isNull);
    expect(bad['read'], ['sv-SE', 'en']);
    // And back: the page follows the browser, not the first answer.
    final good = await run(['sv_SE'], then: ['fr-FR']);
    expect(good['read'], ['fr-FR']);
  });
}
