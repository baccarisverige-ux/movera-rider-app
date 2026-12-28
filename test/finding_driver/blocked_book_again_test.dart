import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';

/// L-BLOCKED-SEARCH-AGAIN: the server refuses a blocked rider's booking, so
/// the sheet after a cancel in the search has no "Book again" for them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() => RiderModeration.current.value = RiderModeration.none);

  testWidgets('Book again goes the moment the rider is blocked', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RideCancelledSheet(route: 'A → B', fee: 'No fee'),
        ),
      ),
    );
    final again = find.byKey(const ValueKey('cancelled-book-again'));
    final home = find.byKey(const ValueKey('cancelled-home'));
    expect(again, findsOneWidget);
    expect(home, findsOneWidget);

    RiderModeration.current.value = const RiderModeration(
      level: ModerationLevel.banned,
    );
    await tester.pump();
    expect(again, findsNothing);
    expect(home, findsOneWidget);
  });
}
