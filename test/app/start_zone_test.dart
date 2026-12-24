import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/bootstrap.dart';

/// L-WEB-UNCAUGHT-ASYNC: the start zone. On the web the start runs in one
/// guarded zone that hands uncaught errors to PlatformDispatcher.onError
/// (the crash reports); on a phone nothing changes: the start runs in the
/// caller's zone, as before (the "Zone mismatch" fix stays: the binding and
/// runApp are made in the same zone either way).
void main() {
  late List<Object> seen;
  late ErrorCallback? before;
  setUp(() {
    seen = [];
    before = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      seen.add(error);
      return true;
    };
  });
  tearDown(() => PlatformDispatcher.instance.onError = before);

  test('phone: the start runs in the caller zone, nothing added', () async {
    final caller = Zone.current;
    Zone? ran;
    await runStartZone(() async => ran = Zone.current, web: false);
    expect(identical(ran, caller), isTrue);
  });

  test('web: an uncaught async error goes to onError', () async {
    await runStartZone(() async {
      Future<void>.delayed(Duration.zero, () => throw StateError('probe'));
    }, web: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(seen, [isA<StateError>()]);
  });

  test('web: the start and what it schedules share one zone', () async {
    Zone? start;
    Zone? later;
    await runStartZone(() async {
      start = Zone.current;
      await Future<void>.delayed(Duration.zero);
      later = Zone.current;
    }, web: true);
    expect(identical(start, later), isTrue);
    expect(identical(start, Zone.root), isFalse);
  });
}
