import 'package:movera_rider/core/web/start_draw_signal_io.dart'
    if (dart.library.js_interop) 'package:movera_rider/core/web/start_draw_signal_web.dart';

/// L-RIDER-SAFARI-START (owner 2026-12-24 12:04, line 1): the page's sign
/// that a frame was really DRAWN, for the start watchdog in web/index.html.
/// Web: `window.moveraFramesDrawn` counts the frames whose drawing step
/// finished (Flutter's frame timings), and `window.moveraRequestFrame()`
/// asks for one frame. Phones: nothing.
void installStartDrawSignal() => webInstallStartDrawSignal();
