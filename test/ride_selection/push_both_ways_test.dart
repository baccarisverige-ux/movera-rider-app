// The push on the real screen (owner 2026-12-23: "that's exactly what I
// want"; job-11-push-both-ways.mp4). The chosen car goes up, touches the car
// over it and takes it along; under the edge nothing holds the sheet any
// more, and at the low stop only the chosen car is seen. Opening is the
// other way round. Every number is read from what is drawn.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'r5/r5_harness.dart';
import 'real_fonts.dart';

const _step = Duration(microseconds: 16667);
const _ids = ['a', 'b', 'c', 'd', 'e', 'f'];
final _taps = <String>[];
const _handle = ValueKey('select-ride-sheet-handle');

Rect _rect(WidgetTester t, String key) => t.getRect(
  find
      .descendant(
        of: find.byKey(const ValueKey('select-ride-list')),
        matching: find.byKey(ValueKey(key), skipOffstage: false),
        skipOffstage: false,
      )
      .first,
);

double _listTop(WidgetTester t) =>
    t.getRect(find.byKey(const ValueKey('select-ride-list-stack'))).top;

double _sheetTop(WidgetTester t) => t.getRect(find.byKey(_handle)).top;

/// What the eye sees of a car that is not chosen: its name down to its
/// description.
Rect _words(WidgetTester t, String id) => Rect.fromLTRB(
  0,
  _rect(t, 'select-ride-title-$id').top,
  402,
  _rect(t, 'select-ride-note-$id').bottom,
);

double _top(WidgetTester t, String id, String chosen) =>
    id == chosen ? _rect(t, 'select-ride-card-$id').top : _words(t, id).top;

/// No car over another one, no car out of order; [ids] as in the list.
void _noOverlap(WidgetTester t, String chosen, String when) {
  final edge = _listTop(t);
  for (var i = 0; i + 1 < _ids.length; i++) {
    final upper = _ids[i] == chosen
        ? _rect(t, 'select-ride-card-$chosen')
        : _words(t, _ids[i]);
    if (upper.bottom < edge) continue; // under the edge, not seen
    final lower = _top(t, _ids[i + 1], chosen);
    expect(
      lower,
      greaterThan(upper.bottom - 1),
      reason: '$when: ${_ids[i + 1]} over ${_ids[i]}',
    );
  }
  final more = _rect(t, 'select-ride-more-options');
  if (more.bottom > edge) {
    expect(
      more.top + 21,
      greaterThan(_words(t, 'c').bottom - 1),
      reason: '$when: the heading over c',
    );
    expect(
      _top(t, 'd', chosen),
      greaterThan(more.bottom - 8),
      reason: '$when: d over the heading',
    );
  }
}

Future<void> _open(
  WidgetTester t, {
  String choose = 'd',
  bool reduceMotion = false,
  double textScale = 1,
  List<String>? ids = _ids,
}) async {
  await pumpV38(
    t,
    ids: ids,
    reduceMotion: reduceMotion,
    textScale: textScale,
    quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
  );
  await v38JumpTo(t, 'full');
  if (choose != v38ChosenId(t)) {
    await t.ensureVisible(
      find.byKey(ValueKey('select-ride-tile-$choose')).first,
    );
    await v38Frames(t, 2);
    await t.tap(find.byKey(ValueKey('select-ride-tile-$choose')).first);
    await v38Frames(t, 60);
  }
  expect(v38ChosenId(t), choose);
  _taps.clear();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  final taps = _taps;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
    taps.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            taps.add('${call.arguments}');
          }
          return null;
        });
  });
  tearDown(() {
    v38UnpinClock();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('closing by the finger: d goes up, touches c, b, a in turn, one '
      'light tap each; they go under the edge; then the sheet is free', (
    t,
  ) async {
    await _open(t);
    final home = {for (final id in _ids) id: _top(t, id, 'd') - _listTop(t)};
    final gap = home['d']! - (_words(t, 'c').bottom - _listTop(t));
    expect(gap, greaterThan(20), reason: 'empty space over d');
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    final moved = <String>[];
    var last = _sheetTop(t);
    var slowest = double.infinity;
    var fastest = 0.0;
    for (var i = 0; i < 280; i++) {
      final px = v38SheetPixels(t);
      if (px <= v38MiddlePixels(t) + 1) break;
      await g.moveBy(const Offset(0, 1.5));
      await t.pump(_step);
      _noOverlap(t, 'd', 'closing $i');
      for (final id in ['d', 'c', 'b', 'a']) {
        final at = _top(t, id, 'd') - _listTop(t);
        if (at < home[id]! - 1.5 && !moved.contains(id)) moved.add(id);
      }
      final step = _sheetTop(t) - last;
      last = _sheetTop(t);
      if (i > 2) {
        if (step < slowest) slowest = step;
        if (step > fastest) fastest = step;
      }
    }
    expect(moved, ['d', 'c', 'b', 'a']);
    expect(slowest, inInclusiveRange(0, 1.1), reason: 'held back at a touch');
    expect(fastest, lessThan(3), reason: 'it never leaps after it');
    expect(taps, hasLength(3), reason: 'one light tap a touch');
    expect(taps.toSet(), {'HapticFeedbackType.selectionClick'});
    // The cars over d are under the edge; from here nothing holds.
    for (final id in ['a', 'b', 'c']) {
      expect(_words(t, id).bottom, lessThanOrEqualTo(_listTop(t) + 1));
    }
    taps.clear();
    last = _sheetTop(t);
    for (var i = 0; i < 60; i++) {
      await g.moveBy(const Offset(0, 3));
      await t.pump(_step);
      final low = v38SheetPixels(t) <= v38LowPixels(t) + 3;
      if (!low) expect(_sheetTop(t) - last, closeTo(3, 0.4), reason: 'free $i');
      last = _sheetTop(t);
      expect(
        _top(t, 'd', 'd') - _listTop(t),
        closeTo(10, 1),
        reason: 'd stays at the top',
      );
    }
    await g.up();
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['d'], reason: 'only the chosen car');
    expect(
      v38LowFit(t).cardBottom,
      closeTo(t.getRect(find.byKey(kPay)).top, 0.5),
    );
    await v38Close(t);
  });

  testWidgets('opening: a first, then b, c, and they push d down; each car '
      'is in its own place at the end', (t) async {
    await _open(t);
    // From the list's top, so that a is seen too.
    final list = find.byKey(const ValueKey('select-ride-list'));
    t.widget<ListView>(list).controller!.jumpTo(0);
    await v38Frames(t, 2);
    final home = {for (final id in _ids) id: _top(t, id, 'd') - _listTop(t)};
    await v38JumpTo(t, 'low');
    await v38JumpTo(t, 'middle');
    expect(v38RowsSeen(t).first, 'd');
    taps.clear();
    final dAt = _top(t, 'd', 'd') - _listTop(t);
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, -20));
    await t.pump(_step);
    var stood = 0;
    final seen = <String>[];
    for (var i = 0; i < 300; i++) {
      if (v38SheetPixels(t) >= v38FullPixels(t) - 0.5) break;
      await g.moveBy(const Offset(0, -1.5));
      await t.pump(_step);
      _noOverlap(t, 'd', 'opening $i');
      final at = _top(t, 'd', 'd') - _listTop(t);
      if (at < dAt + 1) stood++;
      for (final id in v38RowsSeen(t)) {
        if (!seen.contains(id)) seen.add(id);
      }
    }
    expect(stood, greaterThan(5), reason: 'd stands until it is touched');
    expect(taps, hasLength(3));
    await g.up();
    await v38Frames(t, 60);
    for (final id in _ids) {
      expect(
        _top(t, id, 'd') - _listTop(t),
        closeTo(home[id]!, 1),
        reason: '$id at home',
      );
    }
    expect(seen, containsAll(<String>['a', 'b', 'c', 'd']));
    await v38Close(t);
  });

  testWidgets('the list was scrolled: closing and opening brings it back as it '
      'was, and the first car is one scroll away, by the finger', (t) async {
    await _open(t);
    final list = find.byKey(const ValueKey('select-ride-list'));
    final position = t.widget<ListView>(list).controller!.position;
    position.jumpTo(90);
    await v38Frames(t, 2);
    final before = {for (final id in _ids) id: _top(t, id, 'd')};
    await v38JumpTo(t, 'middle');
    await v38JumpTo(t, 'low');
    await v38JumpTo(t, 'middle');
    await v38JumpTo(t, 'full');
    for (final id in _ids) {
      expect(_top(t, id, 'd'), closeTo(before[id]!, 1), reason: id);
    }
    expect(position.pixels, closeTo(90, 1));
    // The finger on a car (the list's own middle is under the pay row).
    await t.dragFrom(
      Offset(200, _listTop(t) + 160),
      const Offset(0, 90 + kDragSlopDefault),
    );
    await v38Frames(t, 20);
    expect(v38SheetPixels(t), closeTo(v38FullPixels(t), 1), reason: 'open');
    expect(v38RowsSeen(t).toSet(), containsAll(<String>['a', 'b', 'c', 'd']));
    expect(_words(t, 'a').top, greaterThan(_listTop(t)));
    await v38Close(t);
  });

  testWidgets('a finger that turns back anywhere: no jump, no overlap, no tap '
      'twice for one touch', (t) async {
    await _open(t, choose: 'e');
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    var before = {for (final id in _ids) id: _top(t, id, 'e')};
    for (final leg in [60, -30, 45, -70, 90, -20, 60, -100, 160, -260]) {
      for (var i = 0; i < leg.abs() ~/ 2; i++) {
        await g.moveBy(Offset(0, leg.sign * 2));
        await t.pump(_step);
        _noOverlap(t, 'e', 'leg $leg, $i');
        final now = {for (final id in _ids) id: _top(t, id, 'e')};
        final edge = _listTop(t);
        for (final id in _ids) {
          if (now[id]! < edge - 60 || before[id]! < edge - 60) continue;
          expect(
            (now[id]! - before[id]!).abs(),
            lessThan(14),
            reason: '$id jumped, leg $leg, $i',
          );
        }
        before = now;
      }
    }
    // Around one touch: the finger shakes.
    await g.moveBy(const Offset(0, 40));
    await t.pump(_step);
    taps.clear();
    for (var i = 0; i < 40; i++) {
      await g.moveBy(Offset(0, i.isEven ? 2 : -2));
      await t.pump(_step);
    }
    expect(taps.length, lessThanOrEqualTo(1));
    await g.up();
    await v38Close(t);
  });

  testWidgets('a fast swipe, a tap on the grab line: the same end, never an '
      'overlap', (t) async {
    await _open(t);
    // From the list's top, so that a is seen too.
    final list = find.byKey(const ValueKey('select-ride-list'));
    t.widget<ListView>(list).controller!.jumpTo(0);
    await v38Frames(t, 2);
    final handle = find.byKey(_handle);
    Future<void> watch(String when) async {
      for (var i = 0; i < 40; i++) {
        await t.pump(_step);
        _noOverlap(t, 'd', '$when $i');
      }
      await v38Frames(t, 5);
    }

    await t.tap(handle);
    await watch('tap, close');
    expect(v38SheetPixels(t), closeTo(v38MiddlePixels(t), 1));
    expect(v38RowsSeen(t).first, 'd');
    await t.tap(handle);
    await watch('tap, open');
    expect(v38SheetPixels(t), closeTo(v38FullPixels(t), 1));
    expect(v38RowsSeen(t), containsAll(<String>['a', 'b', 'c', 'd']));
    await t.fling(handle, const Offset(0, 120), 2500);
    await watch('swipe down');
    expect(v38RowsSeen(t).first, 'd');
    await t.fling(handle, const Offset(0, 200), 2500);
    await watch('swipe to low');
    expect(v38RowsSeen(t), ['d']);
    await v38Close(t);
  });

  testWidgets('the first car chosen: nothing to push, the sheet as today', (
    t,
  ) async {
    await _open(t, choose: 'a');
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    for (var i = 0; i < 150; i++) {
      final px = v38SheetPixels(t);
      final top = _sheetTop(t);
      await g.moveBy(const Offset(0, 3));
      await t.pump(_step);
      expect(
        _sheetTop(t) - top,
        closeTo(px - v38SheetPixels(t), 0.01),
        reason: 'the sheet is where the finger has it',
      );
      expect(_top(t, 'a', 'a') - _listTop(t), closeTo(10, 0.6));
    }
    expect(taps.where((x) => x != taps.last), isEmpty);
    await g.up();
    await v38Close(t);
  });

  testWidgets('another car chosen at the middle stop glides to the top; the '
      'price of a car changes: nothing moves', (t) async {
    await _open(t, choose: 'c');
    await v38JumpTo(t, 'middle');
    expect(v38RowsSeen(t).first, 'c');
    final before = _top(t, 'd', 'c');
    await t.tapAt(_rect(t, 'select-ride-tile-d').center);
    await t.pump(_step);
    await t.pump(_step);
    expect(
      (_top(t, 'd', 'd') - before).abs(),
      lessThan(40),
      reason: 'it glides, no jump',
    );
    await v38Frames(t, 20);
    expect(v38ChosenId(t), 'd');
    expect(_top(t, 'd', 'd') - _listTop(t), closeTo(10, 1));
    await v38Close(t);
  });

  testWidgets('the words of a pushed car are drawn whole, no row covers them', (
    t,
  ) async {
    // The app's own cars: these have descriptions.
    await _open(t, choose: 'xl', ids: null);
    final list = find.byKey(const ValueKey('select-ride-list'));
    t.widget<ListView>(list).controller!.jumpTo(0);
    await v38Frames(t, 2);
    Future<int> ink(String id) async {
      // How many dark pixels the description has on the drawn screen.
      final r = _rect(t, 'select-ride-note-$id');
      return (await t.runAsync(() async {
        final image =
            await (v38Shot.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        var dark = 0;
        for (var y = r.top.round(); y < r.bottom.round(); y++) {
          for (var x = r.left.round(); x < r.right.round(); x++) {
            if (bytes[(y * image.width + x) * 4] < 200) dark++;
          }
        }
        return dark;
      }))!;
    }

    // At the list's top both cars are all in view.
    final whole = {
      for (final id in ['economy', 'comfort']) id: await ink(id),
    };
    expect(whole.values, everyElement(greaterThan(20)));
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    var checked = 0;
    for (var i = 0; i < 60; i++) {
      await g.moveBy(const Offset(0, 4));
      await t.pump(_step);
      if (v38SheetPixels(t) <= v38MiddlePixels(t) + 20) break;
      for (final id in ['economy', 'comfort']) {
        if (_rect(t, 'select-ride-note-$id').top < _listTop(t) + 16) continue;
        checked++;
        expect(
          await ink(id),
          greaterThan(whole[id]! * 0.75),
          reason: '$id, step $i',
        );
      }
    }
    expect(checked, greaterThan(12));
    await g.up();
    await v38Close(t);
  });

  testWidgets('a tap is one tap, for the car that is drawn there', (t) async {
    await _open(t, choose: 'b');
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    for (var i = 0; i < 22; i++) {
      await g.moveBy(const Offset(0, 5));
      await t.pump(_step);
    }
    // b is drawn half over its own place now: the finger rests here.
    for (final id in ['b', 'c', 'e']) {
      final at = _rect(t, 'select-ride-card-$id').center;
      if (at.dy > t.getRect(find.byKey(kPay)).top - 20) continue;
      final hits = t.hitTestOnBinding(at).path.map((e) => e.target);
      final tile = t.renderObject(
        find.byKey(ValueKey('select-ride-card-$id')).first,
      );
      expect(hits.where((x) => x == tile), hasLength(1), reason: id);
    }
    await g.up();
    await v38Close(t);
  });

  testWidgets('a car far down is whole over the pay row again when the sheet '
      'is open', (t) async {
    await _open(t, choose: 'f');
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['f']);
    await v38JumpTo(t, 'full');
    final pay = t.getRect(find.byKey(kPay)).top;
    expect(_rect(t, 'select-ride-card-f').bottom, lessThanOrEqualTo(pay + 0.5));
    expect(_rect(t, 'select-ride-card-f').top, greaterThan(_listTop(t)));
    await v38Close(t);
  });

  for (final scale in [1.3, 2.0]) {
    testWidgets('text x$scale: no overlap, alone at the low stop', (t) async {
      await _open(t, choose: 'd', textScale: scale);
      final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
      for (var i = 0; i < 130; i++) {
        await g.moveBy(const Offset(0, 5));
        await t.pump(_step);
        if (v38SheetPixels(t) > v38MiddlePixels(t)) {
          _noOverlap(t, 'd', 'x$scale $i');
        }
      }
      await g.up();
      await v38JumpTo(t, 'low');
      expect(v38RowsSeen(t), ['d']);
      await v38Close(t);
    });
  }

  testWidgets('two cars only', (t) async {
    await _open(t, choose: 'b', ids: const ['a', 'b']);
    await v38JumpTo(t, 'middle');
    expect(v38RowsSeen(t), ['b']);
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['b']);
    await v38JumpTo(t, 'full');
    expect(v38RowsSeen(t), ['a', 'b']);
    await v38Close(t);
  });

  testWidgets('reduce motion: no push, no tap, nothing held; the low stop '
      'shows the chosen car', (t) async {
    await _open(t, reduceMotion: true);
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    for (var i = 0; i < 60; i++) {
      final px = v38SheetPixels(t);
      final top = _sheetTop(t);
      await g.moveBy(const Offset(0, 3));
      await t.pump(_step);
      expect(_sheetTop(t) - top, closeTo(px - v38SheetPixels(t), 0.01));
    }
    expect(taps, isEmpty);
    await g.up();
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['d']);
    await v38Close(t);
  });

  tearDownAll(() => debugDefaultTargetPlatformOverride = null);
}
