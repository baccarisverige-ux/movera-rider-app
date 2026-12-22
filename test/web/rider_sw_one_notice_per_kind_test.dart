import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L-WEB-ONE-NOTICE (safety, D12): on the web page one notice per ride AND
/// kind. A chat message or a trip moment must never take the place of a
/// Ride Check that waits for an answer, or of a ringing call: the browser
/// replaces a notice only when the tag is the same. The tag is made here, in
/// the page's worker, from data.tripId and data.kind (the server sends both).
/// The driver worker does the same (web/firebase-messaging-sw.js there).
bool _hasNode() {
  try {
    return Process.runSync('node', ['--version']).exitCode == 0;
  } catch (_) {
    return false;
  }
}

Future<String> _tag(String kind, String id) async {
  final run = await Process.run('node', [
    'test/web/firebase_messaging_sw_harness.js',
    'web/firebase-messaging-sw.js',
    'hidden',
    jsonEncode({
      'data': {
        'kind': kind,
        'tripId': 't7',
        'notificationId': id,
        'title': 'Movera',
        'body': kind,
      },
    }),
  ]);
  expect(run.exitCode, 0, reason: '${run.stderr}');
  final shown =
      ((jsonDecode(run.stdout as String) as Map)['shown'] as List).single
          as Map;
  return shown['tag'] as String;
}

void main() {
  test('one ride: a Ride Check, a call, a trip moment and a chat notice '
      'each keep their own notice', () async {
    final tags = [
      await _tag('ride_check', 'n1'),
      await _tag('call_ringing', 'n2'),
      await _tag('trip_update', 'n3'),
      await _tag('chat_message', 'n4'),
    ];
    expect(tags.toSet(), hasLength(4), reason: '$tags');
    for (final tag in tags) {
      expect(tag, startsWith('movera-ride-t7'));
    }
  }, skip: _hasNode() ? false : 'node is not installed');

  test('the same kind again replaces the older notice of that ride', () async {
    expect(await _tag('ride_check', 'n1'), await _tag('ride_check', 'n5'));
    expect(await _tag('trip_update', 'n3'), await _tag('trip_update', 'n6'));
  }, skip: _hasNode() ? false : 'node is not installed');
}
