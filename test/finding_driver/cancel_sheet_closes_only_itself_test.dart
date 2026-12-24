import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';

/// L-RIDER-CANCEL-POP (session C, rider tapping machine, 2026-12-23): when a
/// driver is found while the cancel question is open but another page
/// already stands on top of it, the sheet closed the page on top
/// (Navigator.pop) instead of itself: "Plan your ride" could close with an
/// error. The sheet may only ever close itself.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a driver found under another page closes only the sheet', (
    tester,
  ) async {
    final matched = ValueNotifier<bool>(false);
    addTearDown(matched.dispose);
    Future<bool>? sheet;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => sheet = showCancelSearchSheet(
                  context,
                  takingLonger: false,
                  commit: () async => true,
                  driverMatched: matched,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel ride?'), findsOneWidget);

    // Another page goes on top of the open sheet (as "Plan your ride").
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('page on top')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('page on top'), findsOneWidget);

    // Now a driver is found.
    matched.value = true;
    await tester.pumpAndSettle();

    // Fails on main: the page on top was closed instead of the sheet.
    expect(find.text('page on top'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The sheet itself is closed and answers "not cancelled": back on the
    // page below there is no cancel question left over a found driver.
    expect(await sheet, isFalse);
    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('Cancel ride?'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });
}
