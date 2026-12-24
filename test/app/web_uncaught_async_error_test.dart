@TestOn('browser')
library;

import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Medium (report E, 2026-12-24): on the web an async error that nobody
/// catches must still reach the crash reports. bootstrap.dart:199 sets
/// `PlatformDispatcher.instance.onError` and promises (comment above
/// runFirstScreen) that uncaught errors reach the reports through it. On the
/// web they do not: an error in the root zone is thrown to the browser
/// (an "Error" with no text, the L-RIDER-SAFARI-START signature) and
/// onError is never called. Red until the start catches them.
/// Run: flutter test --platform chrome test/app/web_uncaught_async_error_test.dart
void main() {
  test(
    'an uncaught async error on the web reaches PlatformDispatcher.onError',
    () async {
      final seen = <Object>[];
      final before = PlatformDispatcher.instance.onError;
      PlatformDispatcher.instance.onError = (error, stack) {
        seen.add(error);
        return true;
      };
      addTearDown(() => PlatformDispatcher.instance.onError = before);
      // As in the app: the error is raised outside any guarded zone.
      Zone.root.run(() {
        Future<void>.delayed(Duration.zero, () => throw StateError('probe'));
      });
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(seen, [isA<StateError>()]);
    },
  );
}
