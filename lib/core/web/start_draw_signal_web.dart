import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui';

import 'package:flutter/scheduler.dart';

int _drawn = 0;

/// Counts every frame whose drawing step finished (FramePhase.rasterFinish)
/// on `window.moveraFramesDrawn`, with `window.moveraLastDrawnAt` (ms since
/// the page opened, from the frame's own timing), and offers
/// `window.moveraRequestFrame()`, which schedules one frame. Never throws;
/// no rider data.
void webInstallStartDrawSignal() {
  try {
    globalContext.setProperty('moveraFramesDrawn'.toJS, 0.toJS);
    globalContext.setProperty(
      'moveraRequestFrame'.toJS,
      (() {
        try {
          SchedulerBinding.instance.scheduleForcedFrame();
        } catch (_) {}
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
    // No sign: the watchdog then never reloads.
  }
}
