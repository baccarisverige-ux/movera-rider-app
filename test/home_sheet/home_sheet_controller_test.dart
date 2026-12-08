import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/application/home_sheet_controller.dart';
import 'package:smooth_sheets/smooth_sheets.dart';

/// Phase 141: home_sheet_controller.dart had zero test coverage. Exercises
/// the behavior that does not require a live Sheet widget attached.
///
/// Home sheet v3e step 1 (owner-approved 2026-12-04): the idle close is
/// gone (the sheet never moves by itself) and the grab line moves up one
/// stop, nothing at full.
void main() {
  group('HomeSheetController without an attached sheet', () {
    late SheetController sheet;
    late HomeSheetController controller;

    setUp(() {
      sheet = SheetController();
      controller = HomeSheetController(
        controller: sheet,
        minPixels: () => 100,
        midPixels: () => 300,
      );
    });

    tearDown(() => controller.dispose());

    test('isAtMiddle is false before a sheet client attaches', () {
      expect(controller.isAtMiddle, isFalse);
    });

    test('animateTo/open/close/toggle are no-ops without a client', () async {
      await controller.animateTo(const SheetOffset(1));
      await controller.open();
      controller.close();
      controller.toggle();
      expect(controller.isAtMiddle, isFalse);
    });
  });

  HomeSheetController at(_FakeSheet sheet) => HomeSheetController(
    controller: sheet,
    minPixels: () => 100,
    midPixels: () => 300,
    mid2Pixels: () => 500,
    fullPixels: () => 700,
  );

  // Was rider-r4-26 ("repeated scheduleIdleClose at the middle still
  // collapses once"); v3e: resting at the middle, nothing moves.
  testWidgets('resting at the middle, the sheet never moves by itself', (
    tester,
  ) async {
    final sheet = _FakeSheet(300);
    final controller = at(sheet);
    await tester.pump(const Duration(seconds: 10));
    expect(sheet.moves, isEmpty);
    controller.dispose();
  });

  // APPLEBAR 1.3 (owner 2026-12-08 "Only 2 stops"): down and full. #766's
  // three rests stay in the code (Rule 21) as threeRestStops.
  test('the rests are down and full', () {
    expect(at(_FakeSheet(100)).stops, [100.0, 700.0]);
    expect(at(_FakeSheet(100)).threeRestStops, [100.0, 500.0, 700.0]);
    expect(at(_FakeSheet(100)).legacyStops, [100.0, 300.0, 500.0, 700.0]);
  });

  test('down from full goes to down; close goes down', () {
    final a = _FakeSheet(700);
    at(a).stepDown();
    expect(a.moves, [SheetOffset.absolute(100)]);
    final b = _FakeSheet(700);
    at(b).close();
    expect(b.moves, [SheetOffset.absolute(100)]);
  });

  for (final (from, to) in [(100.0, 700.0), (300.0, 700.0), (500.0, 700.0)]) {
    test('the grab line moves up one stop: $from -> $to', () {
      final sheet = _FakeSheet(from);
      at(sheet).toggle();
      expect(sheet.moves, [SheetOffset.absolute(to)]);
    });
  }

  test('the grab line at full does nothing', () {
    final sheet = _FakeSheet(700);
    at(sheet).toggle();
    expect(sheet.moves, isEmpty);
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
