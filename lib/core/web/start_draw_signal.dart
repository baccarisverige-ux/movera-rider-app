import 'package:movera_rider/core/web/start_draw_signal_io.dart'
    if (dart.library.js_interop) 'package:movera_rider/core/web/start_draw_signal_web.dart';

/// L-RIDER-SAFARI-START (owner 2026-12-24 12:04, line 1): the page's sign
/// that a frame was really DRAWN, for the start watchdog in web/index.html.
/// Web: `window.moveraFramesDrawn` counts the frames whose drawing step
/// finished (Flutter's frame timings), and `window.moveraRequestFrame()`
/// asks for one frame. Phones: nothing.
///
/// [report] gets one line when the watchdog has reloaded this page: did the
/// second start draw, and the engine's own error. No rider data.
void installStartDrawSignal({void Function(String message)? report}) =>
    webInstallStartDrawSignal(report);

/// Hands an error Flutter caught itself to the start watchdog: the page gets
/// no error event for it. Web only; the error's text stays in the page.
void tellStartWatchdog(Object error) => webTellStartWatchdog(error);

/// The line in the crash reports for one reload by the start watchdog.
String startWatchdogLine({required bool worked, required String error}) =>
    'web.start_watchdog reloaded, ${worked ? 'drawn' : 'still empty'}: $error';
