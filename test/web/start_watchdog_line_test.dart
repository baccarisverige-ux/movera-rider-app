import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/web/start_draw_signal.dart';

/// L-RIDER-SAFARI-START: each reload by the start watchdog is one line in
/// the crash reports that says whether the second start drew.
void main() {
  test('the line says whether the second start drew, and the engine error', () {
    const error = 'RuntimeError: Out of bounds memory access';
    expect(
      startWatchdogLine(worked: true, error: error),
      'web.start_watchdog reloaded, drawn: $error',
    );
    expect(
      startWatchdogLine(worked: false, error: error),
      'web.start_watchdog reloaded, still empty: $error',
    );
  });
}
