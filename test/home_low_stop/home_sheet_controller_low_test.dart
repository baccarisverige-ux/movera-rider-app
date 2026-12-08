import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/application/home_sheet_controller.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// HOME-LOW-STOP-TUCK (Fable PLAN OK 1 + 8): the rests are [low, middle,
/// full]; close() and the grab line's step down from full go to MIDDLE (the
/// down stop), never LOW; the grab line from LOW goes to MIDDLE.
///
/// Pure: HomeSheetController.stops must hold LOW as its first rest. The
/// controller takes LOW from Home (the laid-out "Where to?") as the
/// `lowPixels` callback; minPixels stays today's down stop = MIDDLE.
void main() {
  HomeSheetController at(_FakeSheet s) => HomeSheetController(
    controller: s,
    minPixels: () => 300,
    midPixels: () => 400,
    mid2Pixels: () => 500,
    fullPixels: () => 700,
    lowPixels: () => 200,
  );

  test('the rests are three: LOW below the down stop, MIDDLE (= today\'s '
      'down stop), FULL', () {
    final stops = at(_FakeSheet(300)).stops;
    expect(stops, hasLength(3));
    expect(stops[0], lessThan(300));
    expect(stops.sublist(1), [300.0, 700.0]);
  });

  test('close() goes to MIDDLE, also from LOW-ish offsets', () {
    final s = _FakeSheet(700);
    at(s).close();
    expect(s.moves, [SheetOffset.absolute(300)]);
  });

  test('step down from FULL goes to MIDDLE, from MIDDLE to LOW', () {
    final a = _FakeSheet(700);
    at(a).stepDown();
    expect(a.moves, [SheetOffset.absolute(300)]);
    final b = _FakeSheet(300);
    at(b).stepDown();
    expect(b.moves, hasLength(1), reason: 'MIDDLE has a stop below it');
  });

  test('the grab line from LOW goes to MIDDLE, not FULL', () {
    final c = at(_FakeSheet(300));
    final low = c.stops.first;
    final s = _FakeSheet(low);
    at(s).toggle();
    expect(s.moves, [SheetOffset.absolute(300)]);
  });
}

class _FakeSheet extends SheetController {
  _FakeSheet(this.offset);

  final double offset;
  final moves = <SheetOffset>[];

  @override
  bool get hasClient => true;

  @override
  SheetMetrics? get metrics => _Offset(offset);

  @override
  Future<void> animateTo(
    SheetOffset to, {
    Duration duration = const Duration(milliseconds: 300),
    Curve curve = Curves.easeInOut,
  }) async => moves.add(to);
}

class _Offset with SheetMetrics {
  _Offset(this.offset);

  @override
  final double offset;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
