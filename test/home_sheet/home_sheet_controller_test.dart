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

  // 2 stops (owner 2026-12-06): middle and full; the grab line goes to
  // full from anywhere below it.
  test('the two stops are the middle stop and full', () {
    expect(at(_FakeSheet(300)).stops, [300.0, 700.0]);
    expect(at(_FakeSheet(300)).legacyStops, [100.0, 300.0, 500.0, 700.0]);
  });

  test('close goes to the middle stop', () {
    final sheet = _FakeSheet(700);
    at(sheet).close();
    expect(sheet.moves, [SheetOffset.absolute(300)]);
  });

  test('down from full goes to the middle stop', () {
    final sheet = _FakeSheet(700);
    at(sheet).stepDown();
    expect(sheet.moves, [SheetOffset.absolute(300)]);
  });

  for (final (from, to) in [(100.0, 300.0), (300.0, 700.0), (500.0, 700.0)]) {
    test('the grab line goes up to the next stop: $from -> $to', () {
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
