import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';

import 'fake_maps_platform.dart';

/// Point 18: where Google draws its logo now: the bottom-left corner of the
/// map padded with what the map was last TOLD, at the box's place on the
/// screen. How fast a phone's map draws it is not measured here.
class LogoProbe {
  LogoProbe(this.t, this.maps);

  final WidgetTester t;
  final FakeMapsPlatform maps;

  Finder get map => find.byType(CustomGoogleMap);
  EdgeInsets get padding => maps.paddingOf[maps.createdIds.last]!;
  Rect get box => t.getRect(map);
  double get logo => box.bottom - padding.bottom;

  /// The middle of the padded map: the camera's own place on the screen.
  double get centre => (box.top + padding.top + logo) / 2;

  /// 0: the logo stands on [cover] with Google's free space under it; above
  /// 0: it floats higher; below 0: too low or covered.
  /// Of more covers the highest counts.
  /// One below the screen covers nothing.
  double gapTo(Finder cover) {
    var top = t.view.physicalSize.height / t.view.devicePixelRatio;
    for (var i = 0; i < cover.evaluate().length; i++) {
      top = math.min(top, t.getRect(cover.at(i)).top);
    }
    return top - LogoOverSheet.under - logo;
  }

  /// Reads [gapTo] in each of [frames] frames (60 a second); the worst one.
  Future<double> worst(Finder cover, int frames) async {
    var worst = 0.0;
    for (var i = 0; i < frames; i++) {
      await t.pump(const Duration(microseconds: 16667));
      if (cover.evaluate().isEmpty) continue;
      final gap = gapTo(cover);
      if (gap.abs() > worst.abs()) worst = gap;
    }
    return worst;
  }

  /// A drag of [by] in [parts] frames (turning back half way when [back]),
  /// then 60 frames for the way to the stop; the worst gap of all frames.
  Future<double> slide(
    Finder cover,
    double by, {
    int parts = 12,
    bool back = false,
    double grip = 11,
  }) async {
    var worst = 0.0;
    void read() {
      final gap = gapTo(cover);
      if (gap.abs() > worst.abs()) worst = gap;
    }

    const step = Duration(microseconds: 16667);
    final from = t.getRect(cover.first);
    final g = await t.startGesture(Offset(from.left + 30, from.top + grip));
    for (var i = 0; i < parts; i++) {
      final way = back && i >= parts ~/ 2 ? -1 : 1;
      await g.moveBy(Offset(0, way * by / parts), timeStamp: step * (i + 1));
      await t.pump(step);
      read();
    }
    await g.up(timeStamp: step * (parts + 1));
    for (var i = 0; i < 60; i++) {
      await t.pump(step);
      read();
    }
    return worst;
  }
}

/// How far Google's [logo] stands from what one SEES of the promotion tab or
/// card at [card] over a sheet at [sheetTop]: what the sheet covers is no
/// neighbour. Null: nothing of it is seen. While its first 10 points come out
/// ([coming]) the logo is on its way beside it.
({double free, bool coming})? freeOfCard(
  Rect logo,
  Rect card,
  double sheetTop,
) {
  // The tilted tab's round corner.
  final top = card.top + 3;
  if (top >= sheetTop) return null;
  final bottom = math.min(card.bottom, sheetTop);
  return (
    free: [
      logo.left - card.right,
      top - logo.bottom,
      logo.top - bottom,
    ].reduce(math.max),
    coming: sheetTop - top < 10,
  );
}

/// The logo's free space at that place: 10, never covered while it comes out.
double leastFree(({double free, bool coming}) at) =>
    at.coming ? 0 : LogoOverSheet.around - 0.6;
