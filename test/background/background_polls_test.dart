import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/observability/trace_log.dart';

/// 3B job 6 (ANSWERS 19:28): what runs while the app is in the background.
/// The trace switch was read from the server every 30 minutes, also with
/// the app away; it is read again on every return to the front, so the
/// timer only reads while the app is in front.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(
    () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
  );

  test('in the background the trace switch is not read every 30 minutes', () {
    fakeAsync((async) {
      var reads = 0;
      final reader = TraceSwitchReader(() async {
        reads++;
        return null;
      }, TraceLog.instance);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      reader.start();
      async.flushMicrotasks();
      expect(reads, 1, reason: 'the read at start');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      async.elapse(const Duration(hours: 2));
      expect(reads, 1, reason: 'nothing read while away');
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      async.flushMicrotasks();
      expect(reads, 2, reason: 'read again on return to the front');
      async.elapse(const Duration(minutes: 31));
      expect(reads, 3, reason: 'in front: every 30 minutes as before');
      reader.stop();
    });
  });
}
