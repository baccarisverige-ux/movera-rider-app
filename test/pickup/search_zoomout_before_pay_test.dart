import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_hold.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Owner 2026-12-21 (L-RIDER-SEARCH-ZOOMOUT): on Searching the map first
/// zooms out around the pickup; only after that move does
/// [SetPickupHold.startSearching] complete, so the payment sheet rises after
/// it. A stuck or missing map never blocks the sheet past the max wait.
void main() {
  late List<double> zooms;
  late Completer<void> zoomMove;

  Future<SetPickupHold> pumpHeld(WidgetTester tester) async {
    // Made inside the test's fake-async zone, so its callbacks run on pump.
    zooms = [];
    zoomMove = Completer<void>();
    final key = GlobalKey<NavigatorState>();
    final stage = ValueNotifier<HeldBookingStage?>(null);
    late SetPickupHold hold;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SizedBox(),
      ),
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: ValueListenableBuilder<HeldBookingStage?>(
          valueListenable: stage,
          builder: (_, value, _) => value == null
              ? const SizedBox()
              : SetPickupBookingOverlay(
                  stage: stage,
                  pinY: 300,
                  onZoomOut: (by) {
                    zooms.add(by);
                    return zoomMove.future;
                  },
                ),
        ),
      ),
    );
    hold = SetPickupHold(route, stage);
    key.currentState!.push(route).ignore();
    await tester.pumpAndSettle();
    return hold;
  }

  testWidgets('the zoom-out runs and ends before the payment sheet', (
    tester,
  ) async {
    final hold = await pumpHeld(tester);
    final log = <String>[];
    unawaited(hold.startSearching().then((_) => log.add('sheet')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(zooms, [D15Timing.searchZoomBy]);
    expect(D15Timing.searchZoomBy, lessThanOrEqualTo(-2));
    expect(log, isEmpty, reason: 'no sheet while the map still moves');
    log.add('zoomed');
    zoomMove.complete();
    await tester.pump();
    await tester.pump();
    expect(log, ['zoomed', 'sheet']);
  });

  testWidgets('map not ready: the sheet opens after the max wait anyway', (
    tester,
  ) async {
    final hold = await pumpHeld(tester);
    var sheet = false;
    unawaited(hold.startSearching().then((_) => sheet = true));
    await tester.pump();
    await tester.pump(
      D15Timing.searchZoomMaxWait - const Duration(milliseconds: 100),
    );
    expect(sheet, isFalse);
    await tester.pump(const Duration(milliseconds: 200));
    expect(sheet, isTrue);
    expect(
      D15Timing.searchZoomMaxWait,
      lessThanOrEqualTo(const Duration(milliseconds: 900)),
    );
  });

  testWidgets('a second startSearching does not zoom again', (tester) async {
    final hold = await pumpHeld(tester);
    zoomMove.complete();
    var done = 0;
    unawaited(hold.startSearching().then((_) => done++));
    await tester.pump();
    await tester.pump();
    unawaited(hold.startSearching().then((_) => done++));
    await tester.pump();
    await tester.pump();
    expect(done, 2);
    expect(zooms, [D15Timing.searchZoomBy]);
  });

  testWidgets('saved card: the map zooms out but the hold does not wait', (
    tester,
  ) async {
    final hold = await pumpHeld(tester);
    var held = false;
    unawaited(hold.startSearching(waitForZoom: false).then((_) => held = true));
    await tester.pump();
    await tester.pump();
    expect(zooms, [D15Timing.searchZoomBy], reason: 'zoom as on main');
    expect(held, isTrue, reason: 'card hold not delayed by the zoom');
    expect(zoomMove.isCompleted, isFalse);
  });

  testWidgets('saved card then bank check: the check waits for the zoom', (
    tester,
  ) async {
    final hold = await pumpHeld(tester);
    final log = <String>[];
    unawaited(
      hold.startSearching(waitForZoom: false).then((_) => log.add('hold')),
    );
    await tester.pump();
    await tester.pump();
    expect(log, ['hold']);
    // The server answers payment_action_required: before the bank check.
    unawaited(hold.startSearching().then((_) => log.add('bank check')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(log, ['hold'], reason: 'no bank check while the map moves');
    zoomMove.complete();
    await tester.pump();
    await tester.pump();
    expect(log, ['hold', 'bank check']);
    expect(zooms, [D15Timing.searchZoomBy], reason: 'one zoom only');
  });

  testWidgets('pay in car: no Searching, no zoom, nothing waits', (
    tester,
  ) async {
    await pumpHeld(tester);
    // Pay in car never calls startSearching (unchanged from main).
    await tester.pump(const Duration(seconds: 1));
    expect(zooms, isEmpty);
  });
}
