// Plan job 11 (owner 2026-12-22: "when you move the sheet, the map move
// with the sheet", "nice and clean move, not like suddenly move"): at every
// frame the map is as far as the sheet, the logo sits on the sheet's edge,
// and nothing moves after the sheet has stopped. The map is a stand-in that
// writes down what the app sends; how fast Google draws it is not measured.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/maps/sheet_camera_link.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import 'choose_ride_v38_harness.dart';

const _step = Duration(microseconds: 16667);

class _Maps extends FakeMapsPlatform {
  final List<CameraPosition> sent = [];

  /// A slow map: it answers only when this is done.
  Completer<void>? answer;

  CameraPosition? _pose(CameraUpdate update) {
    final json = update.toJson();
    if (json is! List || json.first != 'newCameraPosition') return null;
    return CameraPosition.fromMap(json[1] as Object);
  }

  @override
  Future<void> moveCamera(CameraUpdate update, {required int mapId}) async {
    final pose = _pose(update);
    if (pose != null) sent.add(pose);
    await answer?.future;
  }

  @override
  Future<void> animateCamera(CameraUpdate update, {required int mapId}) =>
      moveCamera(update, mapId: mapId);
}

double _height(WidgetTester t) =>
    t.view.physicalSize.height / t.view.devicePixelRatio;
double _top(WidgetTester t) => _height(t) - v38SheetPixels(t);

/// Screen points between two cameras (a zoom level is 300 at the edge).
double _gap(CameraPosition a, CameraPosition b) {
  final world = 256 * 1.0 * _pow2((a.zoom + b.zoom) / 2);
  final dx = (a.target.longitude - b.target.longitude) / 360 * world;
  final dy = (a.target.latitude - b.target.latitude) / 180 * world;
  return Offset(dx, dy).distance + (a.zoom - b.zoom).abs() * 300;
}

double _pow2(double z) {
  var r = 1.0;
  for (var i = 0; i < z.floor(); i++) {
    r *= 2;
  }
  return r * (1 + (z - z.floor()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GoogleMapsFlutterPlatform previous;
  late _Maps maps;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
    previous = GoogleMapsFlutterPlatform.instance;
    maps = _Maps();
    GoogleMapsFlutterPlatform.instance = maps;
    CustomGoogleMap.debugWaitForMaps = false;
    // A flight measures real time between its frames; on a busy machine that
    // is not the test's time. Standing still it counts one frame a frame.
    final still = DateTime.now();
    MapView.now = () => still;
  });
  tearDown(() {
    MapView.now = DateTime.now;
    v38UnpinClock();
    GoogleMapsFlutterPlatform.instance = previous;
    CustomGoogleMap.debugWaitForMaps = null;
  });

  // The real things that change the picture while the sheet rests: never a
  // sudden zoom, the pins never blink.
  // First in this file: the app keeps the pins' pictures it is making, and a
  // test that ends before they are made leaves them unfinished for the next.
  testWidgets('the promotion line appears, another car is chosen: the map '
      'glides or stands still, the pins stay', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(
      t,
      ids: const ['a', 'b', 'c'],
      quotes: V38DemoQuotes(discountMinor: 2590),
    );
    await v38Frames(t, 120);
    final view = mapViewOf(AppScope.instance.maps.controller!);
    Set<String> pins() => {
      for (final m
          in t
              .widget<CustomGoogleMap>(
                find.byKey(const ValueKey('select-ride-map')),
              )
              .markers!)
        if (const {'pickup', 'destination'}.contains(m.markerId.value))
          m.markerId.value,
    };
    // The pins are drawn pictures: they need real time.
    for (var i = 0; i < 40 && pins().length < 2; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(_step);
    }
    expect(pins(), {'pickup', 'destination'});
    await v38Frames(t, 60);
    Future<void> glides(String what) async {
      final start = view.pose!;
      var last = start;
      var biggest = 0.0;
      for (var i = 0; i < 60; i++) {
        await t.pump(_step);
        expect(pins(), {'pickup', 'destination'}, reason: '$what, frame $i');
        final step = _gap(view.pose!, last);
        if (step > biggest) biggest = step;
        last = view.pose!;
      }
      final way = _gap(start, last);
      expect(
        biggest,
        lessThanOrEqualTo(way * 0.2 + 0.5),
        reason: '$what: jump',
      );
      maps.sent.clear();
      for (var i = 0; i < 60; i++) {
        await t.pump(_step);
      }
      expect(maps.sent, isEmpty, reason: '$what: then it is still');
    }

    AppScope.instance.promotion.value = v38Promotion;
    await glides('the promotion line');
    await t.tap(find.byKey(const ValueKey('select-ride-tile-b')));
    await glides('another car');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });

  group('the newest place only', () {
    CameraPosition at(double zoom) =>
        CameraPosition(target: const LatLng(59, 18), zoom: zoom);

    test('a slow map: old places are dropped, the last one lands last', () {
      final asked = <double>[];
      final answers = <Completer<void>>[];
      final link = SheetCameraLink(
        place: (p) {
          asked.add(p.zoom);
          final done = Completer<void>();
          answers.add(done);
          return done.future;
        },
      );
      fakeStep() async {
        await Future<void>.delayed(Duration.zero);
      }

      return () async {
        for (var i = 1; i <= 10; i++) {
          link.show(at(i.toDouble()));
        }
        expect(asked, [1]);
        answers.last.complete();
        await fakeStep();
        expect(asked, [1, 10], reason: '2 to 9 are never sent');
        link.show(at(10));
        answers.last.complete();
        await fakeStep();
        expect(asked, [1, 10], reason: 'the same place is not sent again');
      }();
    });

    test('in between: the share of the way', () {
      const low = CameraPosition(target: LatLng(59.30, 18.00), zoom: 13);
      const mid = CameraPosition(target: LatLng(59.32, 18.04), zoom: 12);
      final half = SheetCameraLink.between(low, mid, 0.5);
      expect(half.zoom, closeTo(12.5, 1e-9));
      expect(half.target.longitude, closeTo(18.02, 1e-9));
      expect(half.target.latitude, closeTo(59.31, 1e-4));
      expect(SheetCameraLink.between(low, mid, -1), low);
      expect(SheetCameraLink.between(low, mid, 2), mid);
    });
  });

  testWidgets('the map is as far as the sheet in every frame, the logo on '
      'its edge, nothing after the rest', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(t);
    await v38Frames(t, 120);
    final map = AppScope.instance.maps.controller;
    expect(map, isNotNull, reason: 'the stand-in map is there');

    CameraPosition now() => mapViewOf(map!).pose!;
    Future<double> rest(String stop) async {
      await v38JumpTo(t, stop);
      await v38Frames(t, 40);
      return v38SheetPixels(t);
    }

    final lowPx = await rest('low');
    final lowPose = now();
    final midPx = await rest('middle');
    final midPose = now();
    expect(_gap(lowPose, midPose), greaterThan(20), reason: 'the map moves');

    void inStep(String when) {
      final share = ((v38SheetPixels(t) - lowPx) / (midPx - lowPx)).clamp(
        0.0,
        1.0,
      );
      final want = SheetCameraLink.between(lowPose, midPose, share);
      expect(_gap(now(), want), lessThan(1.5), reason: 'map in step, $when');
      final box = t.getRect(find.byKey(const ValueKey('select-ride-map')));
      final pad = t
          .widget<CustomGoogleMap>(
            find.byKey(const ValueKey('select-ride-map')),
          )
          .padding;
      expect(pad.top, pad.bottom);
      // Point 18 (owner 2026-12-22: the Google logo "must move with the sheet
      // like smoothly, like it's one part"): the logo's own free space.
      expect(
        box.bottom - pad.bottom + LogoOverSheet.under,
        closeTo(_top(t), 1),
        reason: 'logo on the edge, $when',
      );
    }

    Future<void> slide(String name, double by, int frames) async {
      final g = await t.startGesture(Offset(200, _top(t) + 12));
      for (var i = 0; i < frames; i++) {
        await g.moveBy(Offset(0, by), timeStamp: _step * (i + 1));
        await t.pump(_step);
        inStep('$name, finger $i');
      }
      await g.up(timeStamp: _step * (frames + 1));
      for (var i = 0; i < 45; i++) {
        await t.pump(_step);
        inStep('$name, free $i');
      }
      maps.sent.clear();
      for (var i = 0; i < 60; i++) {
        await t.pump(_step);
      }
      expect(maps.sent, isEmpty, reason: '$name: nothing after the rest');
    }

    // The finger turns back halfway: the map turns in the same frame.
    Future<void> turnBack() async {
      final g = await t.startGesture(Offset(200, _top(t) + 12));
      for (var i = 0; i < 24; i++) {
        final down = i < 9 || i > 17;
        await g.moveBy(Offset(0, down ? 14 : -11), timeStamp: _step * (i + 1));
        await t.pump(_step);
        inStep('turning back $i');
      }
      await g.up(timeStamp: _step * 25);
      for (var i = 0; i < 45; i++) {
        await t.pump(_step);
        inStep('turned back, free $i');
      }
    }

    // A swipe caught by the finger while it runs: both stand still.
    Future<void> stopped() async {
      final g = await t.startGesture(Offset(200, _top(t) + 12));
      for (var i = 0; i < 5; i++) {
        await g.moveBy(const Offset(0, 22), timeStamp: _step * (i + 1));
        await t.pump(_step);
      }
      await g.up(timeStamp: _step * 6);
      await t.pump(_step);
      await t.pump(_step);
      inStep('swipe runs');
      final h = await t.startGesture(Offset(200, _top(t) + 40), pointer: 31);
      await t.pump(_step);
      final px = v38SheetPixels(t);
      final held = now();
      for (var i = 0; i < 12; i++) {
        await t.pump(_step);
        inStep('caught $i');
      }
      expect(v38SheetPixels(t), closeTo(px, 0.5), reason: 'the sheet waits');
      expect(_gap(now(), held), lessThan(1.5), reason: 'so does the map');
      await h.up(timeStamp: _step * 30);
      for (var i = 0; i < 60; i++) {
        await t.pump(_step);
        inStep('let go $i');
      }
    }

    await turnBack();
    await rest('middle');
    await stopped();
    await rest('middle');
    await slide('MIDDLE to LOW', 10, 10);
    expect(v38SheetPixels(t), closeTo(lowPx, 1));
    await slide('LOW to MIDDLE', -10, 10);
    expect(v38SheetPixels(t), closeTo(midPx, 1));
    await slide('MIDDLE to FULL', -10, 10);
    await slide('FULL to MIDDLE', 10, 10);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the rider moved the map: a drag of the sheet leaves it; the '
      'next stop takes it back; no address and no price is asked', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final asked = <String>[];
    final print = debugPrint;
    debugPrint = (m, {wrapWidth}) => asked.add(m ?? '');
    try {
      await pumpV38(t);
      await v38Frames(t, 120);
      final view = mapViewOf(AppScope.instance.maps.controller!);
      asked.clear();
      // Another place, by hand.
      view
        ..pose = const CameraPosition(target: LatLng(59.4, 18.2), zoom: 14)
        ..movedByHandAt = DateTime.now();
      maps.sent.clear();
      final g = await t.startGesture(Offset(200, _top(t) + 12));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, 12), timeStamp: _step * (i + 1));
        await t.pump(_step);
      }
      expect(maps.sent, isEmpty, reason: 'the map is the rider\'s');
      await g.up(timeStamp: _step * 11);
      for (var i = 0; i < 80; i++) {
        await t.pump(_step);
      }
      expect(maps.sent, isNotEmpty, reason: 'the next stop takes it back');
      expect(view.movedByHandAt, isNull);
      // And from here the map goes with the sheet again.
      maps.sent.clear();
      final h = await t.startGesture(Offset(200, _top(t) + 12));
      for (var i = 0; i < 6; i++) {
        await h.moveBy(const Offset(0, -12), timeStamp: _step * (i + 1));
        await t.pump(_step);
      }
      expect(maps.sent.length, greaterThan(3));
      await h.up(timeStamp: _step * 7);
      for (var i = 0; i < 40; i++) {
        await t.pump(_step);
      }
      expect(
        asked.where((m) => m.contains('geocode') || m.contains('/quotes')),
        isEmpty,
      );
    } finally {
      debugPrint = print;
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 30));
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a place that waited for a slow map never pulls the map back '
      'after the rider moved it', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(t);
    await v38Frames(t, 120);
    final view = mapViewOf(AppScope.instance.maps.controller!);
    maps.sent.clear();
    final slow = maps.answer = Completer<void>();
    final g = await t.startGesture(Offset(200, _top(t) + 12));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, 8), timeStamp: _step * (i + 1));
      await t.pump(_step);
    }
    expect(maps.sent, hasLength(1), reason: 'the others wait for the map');
    // A second finger moves the map and lifts.
    final hand = await t.startGesture(const Offset(200, 220), pointer: 977);
    for (var i = 0; i < 6; i++) {
      await hand.moveBy(const Offset(8, 8), timeStamp: _step * (13 + i));
      await t.pump(_step);
    }
    await hand.up(timeStamp: _step * 20);
    expect(view.touching, isFalse);
    expect(view.movedByHandAt, isNotNull);
    maps.answer = null;
    slow.complete();
    for (var i = 0; i < 10; i++) {
      await t.pump(_step);
    }
    expect(maps.sent, hasLength(1), reason: 'the map is the rider\'s');
    expect(view.movedByHandAt, isNotNull);
    await g.up(timeStamp: _step * 32);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a sheet that moves under a flight: softly onto its way, no '
      'jump', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(t);
    await v38Frames(t, 120);
    final controller = AppScope.instance.maps.controller!;
    final view = mapViewOf(controller);
    // A flight from far away is on (as when the road line loads).
    await placeCameraAt(
      controller,
      CameraPosition(
        target: LatLng(
          view.pose!.target.latitude + 0.02,
          view.pose!.target.longitude,
        ),
        zoom: view.pose!.zoom,
      ),
    );
    unawaited(
      easeCameraTo(
        controller,
        const CameraPosition(target: LatLng(59.33, 18.06), zoom: 13),
        duration: const Duration(milliseconds: 700),
      ),
    );
    await t.pump(_step);
    await t.pump(_step);
    var last = view.pose!;
    final start = last;
    final g = await t.startGesture(Offset(200, _top(t) + 12));
    var biggest = 0.0;
    for (var i = 0; i < 40; i++) {
      if (i < 12) {
        await g.moveBy(const Offset(0, 10), timeStamp: _step * (i + 1));
      }
      if (i == 12) await g.up(timeStamp: _step * 13);
      await t.pump(_step);
      final step = _gap(view.pose!, last);
      if (step > biggest) biggest = step;
      last = view.pose!;
    }
    final way = _gap(start, last);
    expect(way, greaterThan(100), reason: 'it had to go far');
    expect(biggest, lessThan(way * 0.2), reason: 'never most of it at once');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('another framing at rest (a road line, the promotion row): a '
      'glide, then still', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(t);
    await v38Frames(t, 120);
    await v38JumpTo(t, 'low');
    await v38Frames(t, 40);
    final view = mapViewOf(AppScope.instance.maps.controller!);
    maps.sent.clear();
    // The room over the map changes, as those do.
    t.view.padding = FakeViewPadding(top: 130 * t.view.devicePixelRatio);
    addTearDown(t.view.resetPadding);
    final start = view.pose!;
    var last = start;
    var biggest = 0.0;
    for (var i = 0; i < 40; i++) {
      await t.pump(_step);
      final step = _gap(view.pose!, last);
      if (step > biggest) biggest = step;
      last = view.pose!;
    }
    final way = _gap(start, last);
    expect(way, greaterThan(10), reason: 'the framing is another one');
    expect(biggest, lessThan(way * 0.2), reason: 'a glide, no jump');
    maps.sent.clear();
    for (var i = 0; i < 60; i++) {
      await t.pump(_step);
    }
    expect(maps.sent, isEmpty, reason: 'then it is still');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('reduce motion: the sheet and the map are at the stop at once', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await pumpV38(t, reduceMotion: true);
    await v38Frames(t, 120);
    final view = mapViewOf(AppScope.instance.maps.controller!);
    final g = await t.startGesture(Offset(200, _top(t) + 12));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 12), timeStamp: _step * (i + 1));
      await t.pump(_step);
    }
    await g.up(timeStamp: _step * 11);
    await t.pump(_step);
    await t.pump(_step);
    final px = v38SheetPixels(t);
    final pose = view.pose!;
    for (var i = 0; i < 40; i++) {
      await t.pump(_step);
    }
    expect(v38SheetPixels(t), closeTo(px, 0.5));
    expect(_gap(view.pose!, pose), lessThan(1.5));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 30));
    debugDefaultTargetPlatformOverride = null;
  });
}
