import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// L-WEB-NOTICE-OLD-MOMENT (JOBS-2026-12-23 G, after H's server proof
/// 34fddcac): the server's push data holds only notificationId, kind and
/// deepLink (dispatcher.ts:177-179): no tripId. The worker's tag then fell
/// back to notificationId, so each moment of a ride was its own notice and
/// an old "Driver found" stayed beside the cancellation. The ride is read
/// from the deepLink (movera://trips/{tripId}): one notice per ride and
/// kind, the newest moment replaces the older.
bool _hasNode() {
  try {
    return Process.runSync('node', ['--version']).exitCode == 0;
  } catch (_) {
    return false;
  }
}

Future<String?> _tag(Map<String, String> data) async {
  final run = await Process.run('node', [
    'test/web/firebase_messaging_sw_harness.js',
    'web/firebase-messaging-sw.js',
    'hidden',
    jsonEncode({
      'notification': {'title': 'Movera', 'body': data['kind']},
      'data': data,
    }),
  ]);
  expect(run.exitCode, 0, reason: '${run.stderr}');
  final shown =
      ((jsonDecode(run.stdout as String) as Map)['shown'] as List).single
          as Map;
  return shown['tag'] as String?;
}

Map<String, String> _push(
  String id,
  String link, [
  String kind = 'trip_update',
]) => {'notificationId': id, 'kind': kind, 'deepLink': link};

void main() {
  final skip = _hasNode() ? false : 'node is not installed';

  test(
    'two moments of one ride, as the server sends them: one notice',
    () async {
      final found = await _tag(_push('n1', 'movera://trips/trp_7'));
      final cancelled = await _tag(_push('n2', 'movera://trips/trp_7'));
      expect(found, 'movera-ride-trp_7-trip_update');
      expect(cancelled, found);
    },
    skip: skip,
  );

  test('two rides keep their own notices; other kinds keep theirs', () async {
    expect(
      await _tag(_push('n1', 'movera://trips/trp_7')),
      isNot(await _tag(_push('n2', 'movera://trips/trp_8'))),
    );
    expect(
      await _tag(_push('n3', 'movera://trips/trp_7', 'ride_check')),
      isNot(await _tag(_push('n4', 'movera://trips/trp_7'))),
    );
  }, skip: skip);

  test(
    'a link with more after the id, or a query, gives the same ride',
    () async {
      expect(
        await _tag(_push('n1', 'movera://trips/trp_7/chat?x=1')),
        'movera-ride-trp_7-trip_update',
      );
    },
    skip: skip,
  );

  test('no trip in the link: its own notice, as before', () async {
    expect(await _tag(_push('n9', 'movera://wallet')), 'n9');
  }, skip: skip);
}
