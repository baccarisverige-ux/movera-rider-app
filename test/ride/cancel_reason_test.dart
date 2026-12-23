import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> phoneSurface(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  test('searching reasons stay optional and movera-worded', () {
    final reasons = CancellationReason.forPhase(CancelPhase.searching);
    expect(
      reasons.map((r) => r.id),
      containsAll(['wait_too_long', 'pickup_incorrect']),
    );
    expect(
      reasons.map((r) => r.label).join(' '),
      isNot(contains('Selected wrong pickup')),
    );
    expect(reasons, isNot(contains(CancellationReason.driverNotSuitable)));
  });

  test('matched reasons include driver details and drop search-only items', () {
    final reasons = CancellationReason.forPhase(CancelPhase.matched);
    expect(reasons.map((r) => r.id), contains('driver_not_suitable'));
    expect(reasons.map((r) => r.id), isNot(contains('wait_too_long')));
    expect(reasons.map((r) => r.id), isNot(contains('wrong_ride_option')));
  });

  test('keep vs cancel outcomes', () {
    expect(const CancelOutcome.keep().cancelled, isFalse);
    expect(const CancelOutcome.cancel().reasonId, isNull);
    expect(
      const CancelOutcome.cancel(reasonId: 'plans_changed').reasonId,
      'plans_changed',
    );
  });

  // v0.18.186 (contract.json#cancelScreens, "Orsak · valfritt"): the reason
  // is optional, so the cancel button works with or without one.
  testWidgets('the reason is optional: Cancel works without one', (
    tester,
  ) async {
    await phoneSurface(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CancelReasonSheet(phase: CancelPhase.searching)),
      ),
    );
    // Decision 301: the reasons are tiles, without the small heading.
    expect(
      find.byKey(const ValueKey('cancel-reason-plans_changed')),
      findsOneWidget,
    );
    final cancel = find.descendant(
      of: find.byKey(const ValueKey('cancel-reason-submit')),
      matching: find.byType(TextButton),
    );
    expect(tester.widget<TextButton>(cancel).onPressed, isNotNull);
  });

  testWidgets('Skip cancels without a reason', (tester) async {
    await phoneSurface(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              outcome = await showCancelReasonSheet(
                context,
                phase: CancelPhase.searching,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('cancel-reason-submit')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cancel-reason-submit')));
    await tester.pumpAndSettle();
    expect(outcome?.cancelled, isTrue);
    expect(outcome?.reasonId, isNull);
  });

  testWidgets('selected reason enables Cancel ride and is stored', (
    tester,
  ) async {
    await phoneSurface(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              outcome = await showCancelReasonSheet(
                context,
                phase: CancelPhase.matched,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // v0.18.186 (mockup "driver on the way"): the matched wording.
    expect(find.text('Driver or car'), findsOneWidget);
    expect(find.text('Long wait'), findsNothing);
    await tester.ensureVisible(find.text('Driver or car'));
    await tester.pump();
    await tester.tap(find.text('Driver or car'));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('cancel-reason-submit')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cancel-reason-submit')));
    await tester.pumpAndSettle();
    expect(outcome?.cancelled, isTrue);
    expect(outcome?.reasonId, 'driver_not_suitable');
  });

  testWidgets('Keep ride does not cancel', (tester) async {
    await phoneSurface(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              outcome = await showCancelReasonSheet(
                context,
                phase: CancelPhase.searching,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep ride'));
    await tester.pumpAndSettle();
    expect(outcome?.cancelled, isFalse);
  });

  testWidgets('backing out of matched cancel reasons keeps the ride', (
    tester,
  ) async {
    await phoneSurface(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              outcome = await showCancelReasonSheet(
                context,
                phase: CancelPhase.matched,
              );
            },
            child: const Text('open-matched-reasons'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open-matched-reasons'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel ride?'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(outcome?.cancelled, isFalse);
  });

  testWidgets('searching: the reasons are on the cancel sheet (v0.18.186)', (
    tester,
  ) async {
    await phoneSurface(tester);
    CancelOutcome? outcome;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              outcome = await showCancelRideSheet(context, takingLonger: false);
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Decision 301: the reasons are tiles, without the small heading.
    expect(
      find.byKey(const ValueKey('cancel-reason-plans_changed')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('cancel-ride-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Why are you cancelling?'), findsNothing);
    expect(outcome?.cancelled, isTrue);
    expect(outcome?.reasonId, isNull);
  });
}
