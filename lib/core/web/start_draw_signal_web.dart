import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:movera_rider/core/web/start_draw_signal.dart';

int _drawn = 0;

/// Counts every frame whose drawing step finished (FramePhase.rasterFinish)
/// on `window.moveraFramesDrawn`, with `window.moveraLastDrawnAt` (ms since
/// the page opened, from the frame's own timing), and offers
/// `window.moveraRequestFrame()`, which schedules one frame. Never throws;
/// no rider data.
void webInstallStartDrawSignal(void Function(String message)? report) {
  try {
    if (report != null) {
      globalContext.setProperty(
        'moveraOnStartWatchdog'.toJS,
        ((JSBoolean worked, JSString error) {
          report(startWatchdogLine(worked: worked.toDart, error: error.toDart));
        }).toJS,
      );
    }
    globalContext.setProperty('moveraFramesDrawn'.toJS, 0.toJS);
    globalContext.setProperty(
      'moveraRequestFrame'.toJS,
      (() {
        // What it throws, web/index.html catches (drawnNow).
        SchedulerBinding.instance.scheduleForcedFrame();
      }).toJS,
    );
    SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> timings) {
      for (final timing in timings) {
        if (timing.timestampInMicroseconds(FramePhase.rasterFinish) <= 0) {
          continue;
        }
        _drawn++;
        globalContext.setProperty('moveraFramesDrawn'.toJS, _drawn.toJS);
        globalContext.setProperty(
          'moveraLastDrawnAt'.toJS,
          (timing.timestampInMicroseconds(FramePhase.rasterFinish) ~/ 1000)
              .toJS,
        );
      }
    });
  } catch (_) {
    // No sign: the start goes on without it.
  }
}

/// `window.moveraStartError(text)` of web/index.html. Never throws.
void webTellStartWatchdog(Object error) {
  try {
    if (globalContext.has('moveraStartError')) {
      globalContext.callMethod('moveraStartError'.toJS, '$error'.toJS);
    }
  } catch (_) {
    // An older page: nothing to tell.
  }
}
