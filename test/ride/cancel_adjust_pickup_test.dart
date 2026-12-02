import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-11-30 ("when clic pickup incorrect Ask same way to adjust
/// pickup"): "Pickup point is incorrect" offers "Adjust pickup instead?",
/// the same box as "Change destination instead?", on the driver-on-the-way
/// sheet and on the searching "Cancel ride?" sheet. Nothing is cancelled.
void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  final offer = find.byKey(const ValueKey('cancel-adjust-pickup-offer'));
  final button = find.byKey(const ValueKey('cancel-adjust-pickup'));

  Future<void> pick(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump();
  }

  testWidgets('driver on the way: the pickup reason offers Adjust pickup', (
    tester,
  ) async {
    phone(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => outcome = await showCancelRideSheet(
              context,
              takingLonger: false,
              phase: CancelPhase.matched,
              offerDestinationChange: true,
              offerPickupAdjust: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    await pick(tester, 'Pickup point is incorrect');
    expect(find.text('Adjust pickup instead?'), findsOneWidget);
    expect(find.text('Adjust pickup'), findsOneWidget);
    // Another reason hides it again.
    await pick(tester, 'Plans changed');
    expect(offer, findsNothing);
    await pick(tester, 'Pickup point is incorrect');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(outcome?.adjustPickup, isTrue);
    expect(outcome?.cancelled, isFalse);
  });

  testWidgets('no offer where the pickup cannot move', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCancelRideSheet(
              context,
              takingLonger: false,
              phase: CancelPhase.matched,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await pick(tester, 'Pickup point is incorrect');
    expect(offer, findsNothing);
  });

  testWidgets('searching: Adjust pickup closes the sheet, nothing cancelled', (
    tester,
  ) async {
    phone(tester);
    var adjusted = false;
    var committed = false;
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showCancelSearchSheet(
              context,
              takingLonger: false,
              commit: () async => committed = true,
              onAdjustPickup: () => adjusted = true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    await pick(tester, 'Pickup point is incorrect');
    expect(find.text('Adjust pickup instead?'), findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(adjusted, isTrue);
    expect(committed, isFalse);
    expect(result, isFalse);
  });
}
