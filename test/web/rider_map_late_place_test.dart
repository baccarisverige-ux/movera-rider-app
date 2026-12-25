import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Coming Home after a cancelled ride on a slow web page: Home got its map
/// before Flutter had put Home's element in the page. After a quarter of a
/// second the map store took the map back, and Home stayed without one.
void main() {
  late Map<String, dynamic> out;

  setUpAll(() async {
    final run = await Process.run('node', [
      'test/web/rider_map_late_place_harness.js',
      'web/rider_map_camera.js',
    ]);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    out = jsonDecode(run.stdout as String) as Map<String, dynamic>;
    expect(out['pooledAfterFirst'], 1);
  });

  test('a map keeps its screen when the screen comes in the page late', () {
    expect(out['late'], {
      'hasMap': true,
      'known': true,
      'pooled': 0,
      'news': 1,
      'sameMap': true,
    });
  });

  test('a screen that was seen gives its map back when it leaves', () {
    expect(out['left'], {'known': false, 'pooled': 1});
  });

  test('the map of a screen gone before it was seen goes to the next one', () {
    expect(out['gone'], {
      'known': false,
      'nextHasMap': true,
      'created': 1,
      'sameMap': true,
    });
  });

  test('a screen the app closed gives its map back, seen or not', () {
    expect(out['closed'], {'known': false, 'pooled': 1});
  });
}
