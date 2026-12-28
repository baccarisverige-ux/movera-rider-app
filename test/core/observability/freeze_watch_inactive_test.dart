import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/core/observability/crash_catcher.dart';
import 'package:movera_rider/core/observability/crash_files.dart';
import 'package:movera_rider/core/observability/crash_report.dart';

/// Plan point 9 (B20): the freeze watch counted a gap while the app was
/// only "inactive" (screen locking, Control Center, a system sheet) and
/// measured it with the wall clock. Neither is a frozen screen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime wall;
  late Duration mono;
  setUp(() {
    wall = DateTime.utc(2026, 12, 23, 10);
    mono = Duration.zero;
    CrashReport.reportingEnabled = true;
    CrashReport.currentScreen = '/finding-driver';
    CrashBreadcrumbs.instance = CrashBreadcrumbs(clock: () => wall);
  });

  CrashCatcher watch(List<CrashEvent> events) => CrashCatcher(
    files: MemoryCrashFiles(),
    send: events.add,
    clock: () => wall,
    elapsed: () => mono,
  )..start();

  void pass(Duration d) {
    wall = wall.add(d);
    mono += d;
  }

  test('9 s inactive (not paused) is no freeze', () {
    final events = <CrashEvent>[];
    final c = watch(events);
    c.lifecycle(AppLifecycleState.inactive);
    pass(const Duration(seconds: 9));
    c.checkFreeze();
    c.lifecycle(AppLifecycleState.resumed);
    pass(const Duration(seconds: 1));
    c.checkFreeze();
    expect(events, isEmpty);
    c.stop();
  });

  test('the wall clock jumps 9 s, the time that passed is 1 s: no freeze', () {
    final events = <CrashEvent>[];
    final c = watch(events);
    wall = wall.add(const Duration(seconds: 9));
    mono += const Duration(seconds: 1);
    c.checkFreeze();
    expect(events, isEmpty);
    c.stop();
  });

  test('a real 8 s stall in front is still one freeze of 7 s', () {
    final events = <CrashEvent>[];
    final c = watch(events);
    pass(const Duration(seconds: 8));
    c.checkFreeze();
    expect(events.single.freezeMs, 7000);
    c.stop();
  });

  // Owner's phone, 2026-12-23: the screen froze, he left the app, and
  // nothing was ever reported: the tick came after "inactive".
  group('a freeze during which the app leaves the front', () {
    test('is told at the next resume, once', () {
      final events = <CrashEvent>[];
      final c = watch(events);
      pass(const Duration(seconds: 8));
      c.lifecycle(AppLifecycleState.inactive);
      c.checkFreeze();
      c.lifecycle(AppLifecycleState.paused);
      expect(events, isEmpty);
      pass(const Duration(minutes: 3));
      c.lifecycle(AppLifecycleState.resumed);
      expect(events.single.kind, CrashReport.kindFreeze);
      expect(events.single.freezeMs, 7000);
      expect(events.single.screen, '/finding-driver');
      c.lifecycle(AppLifecycleState.inactive);
      c.lifecycle(AppLifecycleState.resumed);
      expect(events, hasLength(1));
      c.stop();
    });

    test('is told at the next start when the app never came back', () {
      final files = MemoryCrashFiles();
      final events = <CrashEvent>[];
      CrashCatcher run() => CrashCatcher(
        files: files,
        send: (e) {
          if (e.kind == CrashReport.kindFreeze) events.add(e);
        },
        clock: () => wall,
        elapsed: () => mono,
      )..start();
      final first = run();
      pass(const Duration(seconds: 8));
      first.lifecycle(AppLifecycleState.inactive);
      first.lifecycle(AppLifecycleState.paused);
      first.stop();
      expect(events, isEmpty);
      run().stop();
      expect(events.single.freezeMs, 7000);
      run().stop();
      expect(events, hasLength(1));
    });
  });
}
