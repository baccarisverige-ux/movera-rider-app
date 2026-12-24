@TestOn('browser')
library;

import 'dart:async';
import 'dart:ui';

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:movera_rider/app/bootstrap.dart';

/// Medium L-WEB-UNCAUGHT-ASYNC (report E, 2026-12-24): on the web an async
/// error that nobody catches must still reach the crash reports.
/// bootstrap.dart sets `PlatformDispatcher.instance.onError`, but on the
/// web an error raised outside a guarded zone is thrown to the browser (an
/// "Error" with no text, the L-RIDER-SAFARI-START signature) and onError is
/// never called. The start ([runStartZone], which [bootstrap] runs in) now
/// hands such errors to onError.
/// The browser must still get it too (once): the release checks find these
/// errors by the page's error event (page.on('pageerror'), six workflows),
/// and in a release build nothing else prints them.
/// Run: flutter test --platform chrome test/app/web_uncaught_async_error_test.dart
void main() {
  test('an uncaught async error in the start reaches onError once AND the '
      'page error event once', () async {
    final seen = <Object>[];
    var pageErrors = 0;
    final before = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      seen.add(error);
      return true;
    };
    addTearDown(() => PlatformDispatcher.instance.onError = before);
    // The page's error event, as Playwright's pageerror sees it; marked
    // handled here so the test runner itself does not fail on it.
    final listener = ((web.Event e) {
      pageErrors++;
      e.preventDefault();
    }).toJS;
    // A debug build throws it from a promise (unhandledrejection), a release
    // build from a timer (error); pageerror sees either.
    for (final type in ['error', 'unhandledrejection']) {
      web.window.addEventListener(type, listener);
      addTearDown(() => web.window.removeEventListener(type, listener));
    }
    // As the app's start: its own async work, nobody awaits the error.
    Zone.root.run(() {
      unawaited(
        runStartZone(() async {
          Future<void>.delayed(Duration.zero, () => throw StateError('probe'));
        }),
      );
    });
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(seen, [isA<StateError>()], reason: 'the crash report, once');
    expect(pageErrors, 1, reason: 'the page error event, once');
  });
}
