// The push on the real screen (owner 2026-12-23: "when try to close the below
// category stuck with the down sheet, so in that moment it push. And feel the
// push"). The list goes down with the sheet; the chosen car's frame is stuck
// on the payment line; the cars over it come down onto it, one by one, and
// go under the sheet's top. Opening is the same way back. Every number is
// read from what is drawn.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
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
/// description, as far as its room is open (New rider design (owner 2027-01-02):
/// at full only).
Rect _words(WidgetTester t, String id) => Rect.fromLTRB(
  0,
  _rect(t, 'select-ride-title-$id').top,
  402,
  math.min(
    _rect(t, 'select-ride-note-$id').bottom,
    _rect(t, 'select-ride-note-reveal-$id').bottom,
  ),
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

double _line(WidgetTester t) =>
    t.getRect(find.byKey(const ValueKey('select-ride-pay-line'))).bottom;

/// Where the list ends on the screen: its last row, or the last car.
double _listEnd(WidgetTester t) {
  final row = find.byKey(const ValueKey('top-rated-row'), skipOffstage: false);
  if (row.evaluate().isNotEmpty) return t.getRect(row).bottom;
  final ids = find
      .descendant(
        of: find.byKey(const ValueKey('select-ride-list')),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key! as ValueKey).value}'.startsWith('select-ride-tile-'),
          skipOffstage: false,
        ),
        skipOffstage: false,
      )
      .evaluate();
  return ids
      .map((e) {
        final box = e.renderObject! as RenderBox;
        return box.localToGlobal(Offset(0, box.size.height)).dy;
      })
      .reduce((a, b) => a > b ? a : b);
}

/// Never an empty space between the end of the list and the payment part.
void _noHole(WidgetTester t, String chosen, String when) {
  final frame = _rect(t, 'select-ride-card-$chosen').bottom;
  final end = _listEnd(t);
  expect(
    frame > end ? frame : end,
    greaterThan(_line(t) - 1.5),
    reason: '$when: empty space over the payment part',
  );
}

Future<void> _open(
  WidgetTester t, {
  String choose = 'd',
  bool reduceMotion = false,
  double textScale = 1,
  bool later = false,
  List<String>? ids = _ids,
}) async {
  final selection = await pumpV38(
    t,
    ids: ids,
    reduceMotion: reduceMotion,
    textScale: textScale,
    quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
  );
  if (later) {
    selection.scheduleFor(DateTime.now().add(const Duration(days: 1)));
    t.element(find.byType(SelectRide)).markNeedsBuild();
    await v38Frames(t, 20);
  }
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

  testWidgets('closing: the list goes down as one piece until d stands on the '
      'line; it is stuck there, c, b and a come down onto it; a light tap '
      'each; alone at the low stop, the frame on the line', (t) async {
    await _open(t);
    final list = t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!;
    list.jumpTo(0);
    await v38Frames(t, 2);
    final start = {for (final id in _ids) id: _top(t, id, 'd') - _listTop(t)};
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    final stuck = <String>[];
    var onLine = false;
    var last = _sheetTop(t);
    var slowest = double.infinity;
    var fastest = 0.0;
    final d = find.descendant(
      of: find.byKey(const ValueKey('select-ride-list')),
      matching: find.byKey(
        const ValueKey('select-ride-card-d'),
        skipOffstage: false,
      ),
    );
    for (var i = 0; i < 500; i++) {
      if (v38SheetPixels(t) <= v38LowPixels(t) + 1) break;
      await g.moveBy(const Offset(0, 1.5));
      await t.pump(_step);
      _noOverlap(t, 'd', 'closing $i');
      _noHole(t, 'd', 'closing $i');
      final bottom = t.getRect(d).bottom;
      if (!onLine && bottom > _line(t) - 1) {
        onLine = true;
        expect(stuck, isEmpty, reason: 'nothing pushes before the line');
      }
      if (onLine) {
        expect(bottom, closeTo(_line(t), 1.2), reason: 'd is stuck, $i');
      }
      for (final id in ['c', 'b', 'a']) {
        // Off its own place under the list's top: it is pushed.
        final off = start[id]! - (_top(t, id, 'd') - _listTop(t));
        if (off > 4 && !stuck.contains(id)) stuck.add(id);
      }
      final step = _sheetTop(t) - last;
      last = _sheetTop(t);
      if (i > 2 && v38SheetPixels(t) > v38LowPixels(t) + 30) {
        if (step < slowest) slowest = step;
        if (step > fastest) fastest = step;
      }
    }
    expect(onLine, isTrue);
    expect(stuck, ['c', 'b', 'a'], reason: 'the nearest first');
    expect(slowest, inInclusiveRange(0, 1.1), reason: 'the push is felt');
    expect(fastest, lessThan(3), reason: 'it never leaps after it');
    expect(taps.length, inInclusiveRange(4, 5), reason: 'line, c, b, a');
    expect(taps.toSet(), {'HapticFeedbackType.selectionClick'});
    await g.up();
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['d'], reason: 'only the chosen car');
    expect(_rect(t, 'select-ride-card-d').bottom, closeTo(_line(t), 1));
    await v38Close(t);
  });

  testWidgets('opening is the same way back: at every height of the sheet each '
      'car is where it was on the way down', (t) async {
    await _open(t);
    final list = t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!;
    list.jumpTo(0);
    await v38Frames(t, 2);
    final sheet = v38Sheet(t).controller!;
    final heights = [
      for (var px = v38FullPixels(t); px > v38LowPixels(t) + 70; px -= 12) px,
      v38MiddlePixels(t),
    ];
    Future<Map<String, double>> at(double px) async {
      sheet.jumpTo(sheet.pixelsToSize(px));
      // The frame's own height settles in 340 ms.
      await v38Frames(t, 25);
      return {for (final id in _ids) id: _top(t, id, 'd')};
    }

    heights.sort((a, b) => b.compareTo(a));
    final down = [for (final px in heights) await at(px)];
    for (var i = heights.length - 1; i >= 0; i--) {
      final up = await at(heights[i]);
      for (final id in _ids) {
        // New rider design (owner 2027-01-02), his film: between the middle
        // stop and full the descriptions (20 pt each) close near the middle
        // and open near full. There, and only there, the way back differs:
        // two neighbours by one description, no car by more than all four.
        final between =
            heights[i] > v38MiddlePixels(t) + .5 &&
            heights[i] < v38FullPixels(t) - .5;
        final off = up[id]! - down[i][id]!;
        expect(
          off,
          closeTo(0, between ? 4 * 20 : 1.6),
          reason: '$id at ${heights[i]}',
        );
        final next = _ids.indexOf(id) + 1;
        if (next < _ids.length) {
          expect(
            up[_ids[next]]! - down[i][_ids[next]]! - off,
            closeTo(0, between ? 20 + 1.6 : 2 * 1.6),
            reason: '$id to the next car at ${heights[i]}',
          );
        }
      }
    }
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
    t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .jumpTo(0);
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
    expect(v38RowsSeen(t), contains('d'));
    await t.tap(handle);
    await watch('tap, open');
    expect(v38SheetPixels(t), closeTo(v38FullPixels(t), 1));
    expect(v38RowsSeen(t), containsAll(<String>['a', 'b', 'c', 'd']));
    await t.fling(handle, const Offset(0, 120), 2500);
    await watch('swipe down');
    expect(v38RowsSeen(t), contains('d'));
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
      // New rider design (owner 2027-01-02): 9 under the handle row.
      expect(_top(t, 'a', 'a') - _listTop(t), closeTo(9, 0.6));
    }
    expect(taps.where((x) => x != taps.last), isEmpty);
    await g.up();
    await v38Close(t);
  });

  testWidgets('another car tapped at the middle stop moves nothing; it is stuck '
      'only when the sheet then closes', (t) async {
    await _open(t, choose: 'a');
    await v38JumpTo(t, 'middle');
    final before = {for (final id in _ids) id: _words(t, id).top};
    await t.tapAt(_rect(t, 'select-ride-tile-b').center);
    await v38Frames(t, 40);
    expect(v38ChosenId(t), 'b');
    for (final id in ['a', 'b']) {
      expect(
        _words(t, id).top,
        // New rider design (owner 2027-01-02), 08-category-middle.png: only the chosen
        // car shows its description and its badge (44 pt): the first one
        // closes, the next ones come up.
        closeTo(before[id]!, 45),
        reason: '$id stands',
      );
    }
    taps.clear();
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    var last = _top(t, 'b', 'b');
    for (var i = 0; i < 150; i++) {
      await g.moveBy(const Offset(0, 2));
      await t.pump(_step);
      _noOverlap(t, 'b', 'down $i');
      _noHole(t, 'b', 'down $i');
      final at = _top(t, 'b', 'b');
      expect(at - last, inInclusiveRange(-1.2, 4), reason: 'no jump, $i');
      last = at;
    }
    expect(taps, isNotEmpty, reason: 'it was stuck and pushed a');
    await g.up();
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['b']);
    await v38JumpTo(t, 'full');
    expect(v38RowsSeen(t).first, 'a');
    await v38Close(t);
  });

  for (final stop in ['full', 'middle']) {
    testWidgets('$stop: a car half under the payment part is tapped: it stays; '
        'when the sheet closes it comes up onto the line softly, and pushes', (
      t,
    ) async {
      await _open(t, choose: 'a', later: false);
      final list = t
          .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
          .controller!;
      list.jumpTo(0);
      await v38JumpTo(t, stop);
      // Put a car half under the payment part: at full by the list, else by
      // the sheet's own height.
      final id = stop == 'full' ? 'f' : 'c';
      final by = v38ListTileRect(t, id).bottom - _line(t) - 40;
      if (stop == 'full') {
        list.jumpTo(list.offset + by);
      } else {
        final sheet = v38Sheet(t).controller!;
        sheet.jumpTo(sheet.pixelsToSize(sheet.pixels + by));
      }
      await v38Frames(t, 3);
      final before = v38ListTileRect(t, id);
      await t.tapAt(Offset(120, (before.top + _line(t)) / 2));
      await v38Frames(t, 40);
      expect(v38ChosenId(t), id);
      expect(
        v38ListTileRect(t, id).top,
        // At full nothing closes; at the middle stop see above.
        closeTo(before.top, stop == 'full' ? 18 : 45),
      );
      final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
      await g.moveBy(const Offset(0, 20));
      await t.pump(_step);
      var last = v38ListTileRect(t, id).bottom;
      var reached = false;
      for (var i = 0; i < 200; i++) {
        if (v38SheetPixels(t) <= v38LowPixels(t) + 2) break;
        await g.moveBy(const Offset(0, 2));
        await t.pump(_step);
        final now = v38ListTileRect(t, id).bottom;
        expect((now - last).abs(), lessThan(5), reason: 'softly, $i');
        _noOverlap(t, id, 'closing $i');
        last = now;
        if ((now - _line(t)).abs() < 1.2) reached = true;
        if (reached) {
          expect(now, closeTo(_line(t), 2), reason: 'on the line, $i');
        }
      }
      expect(reached, isTrue);
      await g.up();
      await v38Close(t);
    });
  }

  for (final later in [false, true]) {
    for (final chosen in ['e', 'f']) {
      testWidgets('owner\'s picture: middle stop, $chosen chosen, '
          '${later ? 'later' : 'now'}: no empty space over the payment part, '
          'at the stop and in a drag; the cars over it fill it', (t) async {
        await _open(t, choose: chosen, later: later);
        await v38JumpTo(t, 'middle');
        _noHole(t, chosen, 'middle');
        expect(
          // New rider design (owner 2027-01-02): the cars over it are lower at the middle
          // stop, so it may stand whole over the line, with the next car
          // under it ([_noHole]); never under the line.
          _rect(t, 'select-ride-card-$chosen').bottom,
          lessThanOrEqualTo(_line(t) + 1),
        );
        expect(v38RowsSeen(t).length, greaterThan(1));
        final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
        for (final leg in [-200, 330, -420]) {
          for (var i = 0; i < leg.abs() ~/ 4; i++) {
            await g.moveBy(Offset(0, leg.sign * 4));
            await t.pump(_step);
            _noHole(t, chosen, 'leg $leg, $i');
            _noOverlap(t, chosen, 'leg $leg, $i');
          }
        }
        await g.up();
        await v38Close(t);
      });
    }
  }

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
      // New rider design (owner 2027-01-02), his film: near the middle stop the descriptions
      // fade and close.
      final middle = v38MiddlePixels(t);
      if (v38SheetPixels(t) <= middle + (v38FullPixels(t) - middle) * 0.4) {
        break;
      }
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

  testWidgets('a screen without a status bar (the web): at full the list '
      'scrolls and stays, and the push works', (t) async {
    await pumpV38(
      t,
      ids: _ids,
      size: const Size(390, 700),
      top: 0,
      bottom: 0,
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    await v38JumpTo(t, 'full');
    final list = t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!;
    await t.dragFrom(Offset(200, _listTop(t) + 200), const Offset(0, -140));
    await v38Frames(t, 20);
    expect(list.offset, greaterThan(60));
    final at = list.offset;
    await v38Frames(t, 20);
    expect(list.offset, at, reason: 'it does not jump back');
    list.jumpTo(0);
    await v38Frames(t, 2);
    await t.tapAt(_rect(t, 'select-ride-tile-c').center);
    await v38Frames(t, 20);
    await v38JumpTo(t, 'low');
    expect(v38RowsSeen(t), ['c']);
    await v38Close(t);
  });

  testWidgets('two cars only', (t) async {
    await _open(t, choose: 'b', ids: const ['a', 'b']);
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
