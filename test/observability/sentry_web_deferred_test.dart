import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Coordinator 2026-12-03 "Go with (b)": with SENTRY_DSN set the Sentry SDK
/// put the live web main.dart.js over its budget. The SDK is only reached
/// through a deferred import, so it ships as its own part file.
void main() {
  test('the Sentry SDK is only reached through the deferred sentry_app', () {
    final start = File('lib/app/crash_catcher_start.dart').readAsStringSync();
    expect(
      RegExp(
        r"import 'package:movera_rider/app/sentry_start_app\.dart'\s+deferred as sentry_app;",
      ).hasMatch(start),
      isTrue,
    );
    expect(start, contains('await sentry_app.loadLibrary();'));
    final eager = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.contains('/observability/sentry_') ||
          f.path.endsWith('app/sentry_start_app.dart')) {
        continue;
      }
      final text = f.readAsStringSync();
      if (text.contains('package:sentry') ||
          RegExp(
            r"import 'package:movera_rider/(app/sentry_start_app|core/observability/sentry_(start|allow|scrub))\.dart';",
          ).hasMatch(text)) {
        eager.add(f.path);
      }
    }
    expect(eager, isEmpty);
  });
}
