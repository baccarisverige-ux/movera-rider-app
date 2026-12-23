import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Point 18 (owner 2026-12-23): in the browser Google's logo and legal text
/// stand on the sheet over the map. Maps JavaScript has no map padding, so
/// the page moves Google's own elements; it never hides or changes them.
void main() {
  test('the page moves the logo and legal text to where the app says, and a '
      'map taken back for another screen starts at its own edge', () async {
    final run = await Process.run('node', [
      'test/web/rider_map_legal_harness.js',
      'web/rider_map_camera.js',
    ]);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    expect(jsonDecode(run.stdout as String), {
      'readyAtOnce': true,
      'before': null,
      'up': '212.5px',
      'down': null,
      'below': null,
      'pooled': 1,
      'afterRelease': null,
    });
  });

  test('the rule only moves them', () {
    final page = File('web/index.html').readAsStringSync();
    final rule = RegExp(
      r'\.gm-style > div > div:has\(> a\[href\*="maps\.google\."\] img\),\s*'
      r'\.gm-style > div > div:has\(> \.gm-style-cc\) \{([^}]*)\}',
    ).firstMatch(page);
    expect(rule, isNotNull);
    expect(
      rule!.group(1)!.trim(),
      'translate: 0 calc(-1 * var(--movera-legal-up, 0px));',
    );
  });
}
