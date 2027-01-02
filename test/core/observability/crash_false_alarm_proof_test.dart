import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/core/observability/crash_catcher.dart';
import 'package:movera_rider/core/observability/crash_files.dart';
import 'package:movera_rider/core/observability/crash_report.dart';

/// Owner 2026-12-04 "Investigate everything, and no fix without real proof"
/// (Rules plan/errors-2026-12-04/README.md, group 2: "App ended without a
/// clean exit (last screen /)" x1 and "The screen froze for 8 s (screen
/// /ride/finding)" x2, rider iPhone 1.0.0). PROOF ONLY: these tests pin what
/// the crash catcher does TODAY for each lifecycle path. No behaviour change.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  setUp(() {
    now = DateTime.utc(2026, 12, 3, 21, 40);
    CrashReport.reportingEnabled = true;
    CrashReport.context = null;
    CrashReport.currentScreen = null;
    CrashBreadcrumbs.instance = CrashBreadcrumbs(clock: () => now);
  });

  CrashCatcher catcherWith(MemoryCrashFiles files, List<CrashEvent> events) =>
      CrashCatcher(
        files: files,
        send: events.add,
        clock: () => now,
        appVersion: '1.0.0',
        build: '1',
      );

  group('(a) freeze watch per lifecycle state', () {
    test('PROOF: 9 s with no tick while INACTIVE (Control Centre, call, '
        'Face ID sheet, app switcher) is reported as a freeze today', () {
      final events = <CrashEvent>[];
      final c = catcherWith(MemoryCrashFiles(), events)..start();
      CrashReport.currentScreen = '/ride/finding';
      c.lifecycle(AppLifecycleState.inactive);
      now = now.add(const Duration(seconds: 9));
      c.checkFreeze();
      // ignore: avoid_print
      print('freeze-proof inactive: ${events.map((e) => e.message).toList()}');
      expect(events.single.kind, 'freeze');
      expect(
        events.single.message,
        'The screen froze for 8 s (screen /ride/finding)',
      );
      c.stop();
    });

    test('PROOF: a gap while HIDDEN or PAUSED is NOT a freeze today', () {
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        final events = <CrashEvent>[];
        final c = catcherWith(MemoryCrashFiles(), events)..start();
        c.lifecycle(AppLifecycleState.inactive);
        c.lifecycle(state);
        now = now.add(const Duration(minutes: 5));
        c.checkFreeze();
        c.lifecycle(AppLifecycleState.inactive);
        c.lifecycle(AppLifecycleState.resumed);
        now = now.add(const Duration(seconds: 1));
        c.checkFreeze();
        expect(events, isEmpty, reason: state.name);
        c.stop();
      }
    });

    test('a real freeze while RESUMED is still reported', () {
      final events = <CrashEvent>[];
      final c = catcherWith(MemoryCrashFiles(), events)..start();
      CrashReport.currentScreen = '/ride/finding';
      now = now.add(const Duration(seconds: 9));
      c.checkFreeze();
      expect(
        events.single.message,
        'The screen froze for 8 s (screen /ride/finding)',
      );
      c.stop();
    });
  });

  group('(b) unclean end per lifecycle state', () {
    test('PROOF: killed while INACTIVE (e.g. swiped away in the app switcher '
        'without reaching the background) = native_crash at the next launch '
        'today', () {
      final files = MemoryCrashFiles();
      final first = catcherWith(files, [])..start();
      first.crumbs.route('/');
      first.lifecycle(AppLifecycleState.inactive);
      first
          .stop(); // the process is gone: no hidden / paused / detached handled
      final events = <CrashEvent>[];
      catcherWith(files, events).start();
      // ignore: avoid_print
      print('kill-proof inactive: ${events.map((e) => e.message).toList()}');
      expect(events.single.kind, 'native_crash');
      expect(
        events.single.message,
        'App ended without a clean exit (last screen /)',
      );
    });

    test('PROOF: killed by the OS after reaching the background (paused or '
        'hidden) is NOT reported today', () {
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        final files = MemoryCrashFiles();
        final first = catcherWith(files, [])..start();
        first.crumbs.route('/');
        first.lifecycle(AppLifecycleState.inactive);
        first.lifecycle(state);
        first.stop();
        final events = <CrashEvent>[];
        catcherWith(files, events).start();
        expect(events, isEmpty, reason: state.name);
      }
    });

    test('a real crash while RESUMED is still reported', () {
      final files = MemoryCrashFiles();
      final first = catcherWith(files, [])..start();
      first.crumbs.route('/');
      first.stop();
      final events = <CrashEvent>[];
      catcherWith(files, events).start();
      expect(events.single.kind, 'native_crash');
    });
  });
}
